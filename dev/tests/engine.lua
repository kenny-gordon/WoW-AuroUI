local function start(saved, isLoggedIn, character)
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.AuroEngineDB = saved
    env.SlashCmdList = {}
    local frame = { events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(_, handler) self.handler = handler end
    local others = {}
    env.CreateFrame = function()
        if not frame.created then frame.created = true; return frame end
        local other = { events = {} }
        function other:RegisterEvent(event) self.events[event] = true end
        function other:UnregisterEvent(event) self.events[event] = nil end
        function other:SetScript(_, handler) self.handler = handler end
        others[#others + 1] = other
        return other
    end
    local state = { combat = false, output = {}, errors = {}, loaded = {} }
    env.print = function(message) state.output[#state.output + 1] = message end
    env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
    env.InCombatLockdown = function() return state.combat end
    env.IsLoggedIn = function() return isLoggedIn or false end
    env.GetUnitName = function(_, full) assert(full); return character or "Test Character" end
    env.C_AddOns = { IsAddOnLoaded = function(name) return state.loaded[name] or false end }
    env.StaticPopupDialogs = {}
    env.StaticPopup_Show = function(which, name, _, data)
        if state.noPopup then return nil end
        state.popup = { which = which, name = name, data = data }
        return state.popup
    end

    local engine = {}
    for _, file in ipairs({ "Core", "Database", "Modules", "Secure", "Skin", "Layout", "Options", "Commands" }) do
        local chunk
        if setfenv then
            chunk = assert(loadfile("AuroEngine/" .. file .. ".lua"))
            setfenv(chunk, env)
        else
            chunk = assert(loadfile("AuroEngine/" .. file .. ".lua", "t", env))
        end
        chunk("AuroEngine", engine)
    end
    return env, frame, engine, state
end

local function fire(frame, event, ...)
    if frame.events[event] then frame.handler(frame, event, ...) end
end

local env, frame, engine, state = start()
assert(env.AuroEngine == engine and env.SLASH_AUROENGINE1 == "/auro")
fire(frame, "ADDON_LOADED", "AnotherAddon")
assert(env.AuroEngineDB == nil)
fire(frame, "ADDON_LOADED", "AuroEngine")
assert(env.AuroEngineDB == nil)
fire(frame, "PLAYER_LOGIN")
assert(env.AuroEngineDB.schema == 2 and engine.db == env.AuroEngineDB)
assert(engine.profileName == "Default" and type(engine.db.profiles.Default) == "table")
assert(engine.db.profileKeys["Test Character"] == "Default")
assert(not frame.events.ADDON_LOADED)
env.SlashCmdList.AUROENGINE("modules")
assert(state.output[1]:find("no modules", 1, true))

local saved = { schema = 1, data = "kept" }
env, frame, engine = start(saved)
fire(frame, "ADDON_LOADED", "AuroEngine")
fire(frame, "PLAYER_LOGIN")
assert(engine.db == saved and env.AuroEngineDB.data == "kept")

for _, bad in ipairs({
    { schema = 3 },
    { schema = 1, profiles = false },
    { schema = 1, profiles = {}, activeProfile = "Missing" },
    { schema = 1, profiles = { Default = {} }, pendingProfile = "Missing" },
    { schema = 1, profiles = { Default = {}, [1] = {} } },
    { schema = 2, profiles = { Default = {} }, profileKeys = { ["Test Character"] = "Missing" } },
}) do
    env, frame = start(bad)
    fire(frame, "ADDON_LOADED", "AuroEngine")
    local ok = pcall(fire, frame, "PLAYER_LOGIN")
    assert(not ok and env.AuroEngineDB == bad)
end

env, frame, engine, state = start()
local calls = {}
local defaults = { enabled = true, layout = { x = 5, y = 10 } }
local first = engine:RegisterModule("First", { defaults = defaults, secure = true, setup = function(db)
    calls[#calls + 1] = "First"
    db.layout.x = 7
end })
engine:RegisterModule("Second", { setup = function()
    calls[#calls + 1] = "Second"
    engine:RegisterModule("Nested", { setup = function() calls[#calls + 1] = "Nested" end })
end })
assert(not pcall(function() engine:RegisterModule("First", { setup = function() end }) end))
assert(not pcall(function() engine:RegisterModule("InvalidControl", {
    setup = function() end, controls = { { label = function() return "Test" end } },
}) end))
assert(not pcall(function() engine:RegisterModule("TooManyControls", {
    setup = function() end, controls = {
        { label = function() end, action = function() end },
        { label = function() end, action = function() end },
        { label = function() end, action = function() end },
        { label = function() end, action = function() end },
    },
}) end))
assert(not pcall(function() engine:RegisterModule("InvalidSettings", {
    setup = function() end, settings = { { type = "range", label = "Width", min = 5, max = 1, step = 1,
        get = function() return 1 end, set = function() end } },
}) end))
assert(not pcall(function() engine:RegisterModule("InvalidDescription", {
    setup = function() end, description = {},
}) end))
fire(frame, "ADDON_LOADED", "AuroEngine")
state.combat = true
fire(frame, "PLAYER_LOGIN")
assert(table.concat(calls, ",") == "Second,Nested")
assert(first.status == "pending" and frame.events.PLAYER_REGEN_ENABLED)
state.combat = false
fire(frame, "PLAYER_REGEN_ENABLED")
assert(table.concat(calls, ",") == "Second,Nested,First")
assert(first.status == "ready" and not frame.events.PLAYER_REGEN_ENABLED)
assert(defaults.layout.x == 5 and engine.db.profiles.Default.First.layout.x == 7)
fire(frame, "PLAYER_REGEN_ENABLED")
assert(#calls == 3)
local late = engine:RegisterModule("Late", { setup = function() calls[#calls + 1] = "Late" end })
assert(late.status == "ready" and calls[4] == "Late")
env.SlashCmdList.AUROENGINE("profile create Raid Healer")
env.SlashCmdList.AUROENGINE("profile use Raid Healer")
assert(engine.profileName == "Default" and engine:GetPendingProfile() == "Raid Healer")
assert(engine:GetModuleDB("First", defaults).layout.x == 7)
local reloaded, reloadFrame, reloadEngine = start(engine.db)
fire(reloadFrame, "ADDON_LOADED", "AuroEngine")
fire(reloadFrame, "PLAYER_LOGIN")
assert(reloadEngine.profileName == "Raid Healer" and reloadEngine:GetPendingProfile() == nil)
assert(reloadEngine:GetModuleDB("First", defaults).layout.x == 5)
assert(reloaded.AuroEngineDB.profiles.Default.First.layout.x == 7)
assert(not reloadEngine:CreateProfile("Raid Healer"))
assert(not reloadEngine:CreateProfile("|bad"))
assert(not reloadEngine:QueueProfile("Missing"))
assert(reloadEngine:QueueProfile("Default"))
assert(reloadEngine:QueueProfile("Raid Healer") and reloadEngine:GetPendingProfile() == nil)
local _, otherFrame, otherEngine = start(engine.db, false, "Test Other")
fire(otherFrame, "ADDON_LOADED", "AuroEngine")
fire(otherFrame, "PLAYER_LOGIN")
assert(otherEngine.profileName == "Default")
assert(otherEngine.db.profileKeys["Test Character"] == "Raid Healer")
assert(otherEngine.db.profileKeys["Test Other"] == "Default")
env.SlashCmdList.AUROENGINE("profile copy Backup Profile")
local backup = engine.db.profiles["Backup Profile"]
assert(backup and backup.First.layout.x == 7 and backup.First ~= engine.db.profiles.Default.First)
backup.First.layout.x = 99
assert(engine.db.profiles.Default.First.layout.x == 7)
assert(not engine:CopyProfile("Missing", "Another"))
assert(not engine:CopyProfile("Default", "Backup Profile"))
assert(not engine:CopyProfile("Default", "|bad"))
assert(not engine:DeleteProfile("Default"))
assert(not engine:DeleteProfile("Raid Healer"))
assert(engine:QueueProfile("Backup Profile"))
assert(not engine:DeleteProfile("Backup Profile"))
assert(engine:QueueProfile("Default"))
engine.db.pendingProfiles["Another Character"] = "Backup Profile"
assert(not engine:DeleteProfile("Backup Profile"))
engine.db.pendingProfiles["Another Character"] = nil
state.noPopup = true
env.SlashCmdList.AUROENGINE("profile delete Backup Profile")
assert(engine.db.profiles["Backup Profile"] and state.output[#state.output]:find("confirmation", 1, true))
state.noPopup = false
env.SlashCmdList.AUROENGINE("profile delete Backup Profile")
assert(state.popup and engine.db.profiles["Backup Profile"])
engine.db.profileKeys["Another Character"] = "Backup Profile"
env.StaticPopupDialogs.AUROUI_DELETE_PROFILE.OnAccept(nil, state.popup.data)
assert(engine.db.profiles["Backup Profile"] and state.output[#state.output]:find("using", 1, true))
engine.db.profileKeys["Another Character"] = nil
env.SlashCmdList.AUROENGINE("profile delete Backup Profile")
env.StaticPopupDialogs.AUROUI_DELETE_PROFILE.OnAccept(nil, state.popup.data)
assert(not engine.db.profiles["Backup Profile"])
state.combat = true
late = engine:RegisterModule("LateSecure", { secure = true, setup = function() calls[#calls + 1] = "LateSecure" end })
assert(late.status == "pending" and frame.events.PLAYER_REGEN_ENABLED)
state.combat = false
fire(frame, "PLAYER_REGEN_ENABLED")
assert(late.status == "ready" and calls[5] == "LateSecure")

engine:RegisterModule("Broken", { setup = function() error("expected failure") end })
assert(engine.modules.Broken.status == "failed" and #state.errors == 1)
assert(state.errors[1]:find("expected failure", 1, true))
engine:RegisterModule("AfterFailure", { setup = function() calls[#calls + 1] = "AfterFailure" end })
assert(engine.modules.AfterFailure.status == "ready")
env.SlashCmdList.AUROENGINE("modules")
assert(state.output[#state.output]:find("AfterFailure", 1, true))
local commandArgs
engine:RegisterModule("Commands", { command = "example", setup = function() end,
    onCommand = function(rest) commandArgs = rest end })
env.SlashCmdList.AUROENGINE("example test value")
assert(commandArgs == "test value")
assert(not pcall(function() engine:RegisterModule("DuplicateCommand", {
    command = "example", setup = function() end, onCommand = function() end,
}) end))
assert(not pcall(function() engine:RegisterModule("ReservedCommand", {
    command = "profile", setup = function() end, onCommand = function() end,
}) end))

local invalid = { schema = 1, profiles = { Default = { First = { layout = 1 } } }, activeProfile = "Default" }
env, frame, engine, state = start(invalid)
engine:RegisterModule("First", { defaults = defaults, setup = function() error("must not run") end })
fire(frame, "ADDON_LOADED", "AuroEngine")
fire(frame, "PLAYER_LOGIN")
assert(engine.modules.First.status == "failed" and #state.errors == 1)
assert(invalid.profiles.Default.First.layout == 1 and invalid.profiles.Default.First.enabled == nil)

env, frame, engine, state = start()
engine:RegisterModule("Broken", { setup = function() error("startup failure") end })
engine:RegisterModule("Healthy", { setup = function() end })
fire(frame, "ADDON_LOADED", "AuroEngine")
fire(frame, "PLAYER_LOGIN")
assert(engine.modules.Broken.status == "failed" and engine.modules.Healthy.status == "ready")
assert(#state.errors == 1)

env, frame, engine, state = start()
state.loaded.OtherFrames = true
local didSetup = false
local conflict = engine:RegisterModule("Conflicted", {
    conflicts = { "OtherFrames" }, secure = true, setup = function() didSetup = true end,
})
local future = engine:RegisterModule("Future", { minApi = 999, setup = function() error("must not run") end })
fire(frame, "ADDON_LOADED", "AuroEngine")
fire(frame, "PLAYER_LOGIN")
assert(conflict.status == "paused" and conflict.conflict == "OtherFrames" and not didSetup)
assert(future.status == "incompatible")
state.combat = true
env.SlashCmdList.AUROENGINE("allow Conflicted")
assert(conflict.status == "pending" and frame.events.PLAYER_REGEN_ENABLED and not didSetup)
state.combat = false
fire(frame, "PLAYER_REGEN_ENABLED")
assert(conflict.status == "ready" and didSetup)
local _, againFrame, againEngine, againState = start(engine.db)
againState.loaded.OtherFrames = true
local again = againEngine:RegisterModule("Conflicted", {
    conflicts = { "OtherFrames" }, setup = function() end,
})
fire(againFrame, "ADDON_LOADED", "AuroEngine")
fire(againFrame, "PLAYER_LOGIN")
assert(again.status == "ready")

env, frame, engine = start(nil, true)
fire(frame, "ADDON_LOADED", "AuroEngine")
assert(engine.loggedIn and not frame.events.PLAYER_LOGIN)

env, frame, engine, state = start()
fire(frame, "ADDON_LOADED", "AuroEngine")
fire(frame, "PLAYER_LOGIN")
local work = {}
assert(engine:WhenSafe("position", function() work[#work + 1] = "immediate" end))
state.combat = true
assert(not engine:WhenSafe("position", function() work[#work + 1] = "old" end))
assert(not engine:WhenSafe("position", function() work[#work + 1] = "new" end))
assert(not engine:WhenSafe("bad", function() error("deferred failure") end))
assert(not engine:WhenSafe("next", function() work[#work + 1] = "next" end))
assert(frame.events.PLAYER_REGEN_ENABLED)
state.combat = false
fire(frame, "PLAYER_REGEN_ENABLED")
assert(table.concat(work, ",") == "immediate,new,next")
assert(#state.errors == 1 and state.errors[1]:find("deferred failure", 1, true))
assert(not frame.events.PLAYER_REGEN_ENABLED)
state.combat = true
engine:WhenSafe("position", function() work[#work + 1] = "stale" end)
state.combat = false
engine:WhenSafe("position", function() work[#work + 1] = "latest" end)
fire(frame, "PLAYER_REGEN_ENABLED")
assert(table.concat(work, ",") == "immediate,new,next,latest")
state.combat = true
engine:WhenSafe("first", function() state.combat = true end)
engine:WhenSafe("second", function() work[#work + 1] = "after combat" end)
state.combat = false
fire(frame, "PLAYER_REGEN_ENABLED")
assert(frame.events.PLAYER_REGEN_ENABLED and #work == 4)
state.combat = false
fire(frame, "PLAYER_REGEN_ENABLED")
assert(work[5] == "after combat" and not frame.events.PLAYER_REGEN_ENABLED)
print("AuroEngine: database, lifecycle, combat deferral and commands passed")

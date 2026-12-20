-- AuroEngine saved data (AceDB), profiles, dual spec, module lifecycle,
-- combat deferral and commands.
local loadLibs = dofile("dev/tests/support/libs.lua")
local client = dofile("dev/tests/support/client.lua")
local CHARACTER = "Test Character - Test Realm"

local function start(saved, isLoggedIn, character, talents)
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.AuroEngineDB = saved
    env.SlashCmdList = {}
    local frame = { events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(_, handler) self.handler = handler end
    local others = {}
    -- The first frame is the engine's event frame; the rest are shared client
    -- widgets (the engine's windows and dialogs).
    env.CreateFrame = function(kind, name, parent)
        if not frame.created then frame.created = true; return frame end
        local other = client.widget(kind, name, parent)
        function other:SetScript(script, handler)
            self.scripts[script] = handler
            if script == "OnEvent" then self.handler = handler end
        end
        if name then env[name] = other end
        others[#others + 1] = other
        return other
    end
    env.UIParent = client.widget("Frame", "UIParent")
    env.UIParent.width, env.UIParent.height = 1920, 1080
    env.GameTooltip = client.widget("GameTooltip", "GameTooltip")
    env.UISpecialFrames = {}
    local state = { combat = false, output = {}, errors = {}, loaded = {}, talents = talents }
    env.print = function(message) state.output[#state.output + 1] = message end
    env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
    env.InCombatLockdown = function() return state.combat end
    env.IsLoggedIn = function() return isLoggedIn or false end
    env.C_AddOns = { IsAddOnLoaded = function(name) return state.loaded[name] or false end }
    env.GetNumTalentGroups = function() return state.talents and state.talents.count end
    env.GetActiveTalentGroup = function() return state.talents and state.talents.active end
    local libs = loadLibs(env, { name = character })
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
    for _, other in ipairs(others) do
        if other.events.ACTIVE_TALENT_GROUP_CHANGED then state.talentFrame = other end
        if other.events.ADDON_ACTION_BLOCKED then state.logFrame = other end
    end
    state.others = others
    state.logout = libs.logout
    return env, frame, engine, state
end

local function fire(frame, event, ...)
    if frame.events[event] then frame.handler(frame, event, ...) end
end

local function login(frame)
    fire(frame, "ADDON_LOADED", "AuroEngine")
    fire(frame, "PLAYER_LOGIN")
end

local function lastOutput(state) return state.output[#state.output] or "" end

local function changeTalents(state, active)
    state.talents.active = active
    state.talentFrame.handler(state.talentFrame, "ACTIVE_TALENT_GROUP_CHANGED")
end

-- First run -------------------------------------------------------------------
local env, frame, engine, state = start()
assert(env.AuroEngine == engine and env.SLASH_AUROENGINE1 == "/auro" and engine.apiVersion == 1)
fire(frame, "ADDON_LOADED", "AnotherAddon")
assert(env.AuroEngineDB == nil)
fire(frame, "ADDON_LOADED", "AuroEngine")
assert(env.AuroEngineDB == nil)
fire(frame, "PLAYER_LOGIN")
local db = env.AuroEngineDB
assert(db.baseline == "AuroUI" and db.schema == 1 and engine.db == db and engine.ace)
assert(engine.characterKey == CHARACTER and engine.profileName == "Default")
assert(db.profileKeys[CHARACTER] == "Default")
assert(engine.settings.appearance.palette == "charcoal" and engine.settings.layout.gridSize == 32)
assert(not frame.events.ADDON_LOADED and not frame.events.PLAYER_LOGIN)
env.SlashCmdList.AUROENGINE("modules")
assert(lastOutput(state):find("no modules", 1, true))
env.SlashCmdList.AUROENGINE("db")
assert(table.concat(state.output, "\n"):find("First recorded session", 1, true))
state.logout()
local _, frame2, engine2, state2 = start(db)
login(frame2)
assert(engine2.priorSessions == 1)
env.SlashCmdList = nil

-- Logging in after a reload while already logged in.
env, frame, engine = start(nil, true)
fire(frame, "ADDON_LOADED", "AuroEngine")
assert(engine.loggedIn and engine.ace and not frame.events.PLAYER_LOGIN)

-- Development data from before the AceDB baseline starts fresh.
env, frame, engine, state = start({ schema = 2, profiles = { Default = { Old = { value = 1 } } } })
login(frame)
assert(env.AuroEngineDB.baseline == "AuroUI" and not env.AuroEngineDB.profiles.Default.Old)
assert(state.output[1]:find("earlier development build", 1, true))

-- Saved data AuroUI cannot read is left alone and reported, not thrown.
for _, bad in ipairs({
    "broken",
    { baseline = "Other", schema = 1 },
    { baseline = "AuroUI", schema = 2 },
    { baseline = "AuroUI", schema = 0 },
    { baseline = "AuroUI", schema = 1, profiles = false },
    { baseline = "AuroUI", schema = 1, namespaces = 4 },
}) do
    local badEnv, badFrame, badEngine, badState = start(bad)
    local ran = badEngine:RegisterModule("Waiting", { setup = function() error("must not run") end })
    assert(pcall(login, badFrame))
    assert(badEnv.AuroEngineDB == bad and not badEngine.ace and badEngine.dbError and badEngine.startFailed)
    assert(ran.status == "pending" and #badState.errors == 0)
    if type(bad) == "table" then assert(bad.probe == nil) end
    assert(badState.output[1]:find("/auro db", 1, true))
    badEnv.SlashCmdList.AUROENGINE("grid")
    assert(lastOutput(badState):find("/auro db", 1, true))
    badEnv.SlashCmdList.AUROENGINE("db")
    assert(lastOutput(badState):find("not available", 1, true))
    badEnv.SlashCmdList.AUROENGINE("")
    assert(#badState.errors == 0)
end

-- Module lifecycle --------------------------------------------------------------
env, frame, engine, state = start()
local calls = {}
local defaults = { enabled = true, layout = { x = 5, y = 10 } }
local first = engine:RegisterModule("First", { defaults = defaults, secure = true,
    setup = function(data) calls[#calls + 1] = "First"; data.layout.x = 7 end,
    onProfile = function() end })
engine:RegisterModule("Second", { setup = function()
    calls[#calls + 1] = "Second"
    engine:RegisterModule("Nested", { setup = function() calls[#calls + 1] = "Nested" end,
        onProfile = function() end })
end, onProfile = function() end })
for _, bad in ipairs({
    { setup = function() end, controls = { { label = function() return "Test" end } } },
    { setup = function() end, controls = {
        { label = function() end, action = function() end }, { label = function() end, action = function() end },
        { label = function() end, action = function() end }, { label = function() end, action = function() end } } },
    { setup = function() end, settings = { { type = "range", label = "Width", min = 5, max = 1, step = 1,
        get = function() return 1 end, set = function() end } } },
    { setup = function() end, description = {} },
    { setup = function() end, version = 0 },
    { setup = function() end, version = 1.5 },
    { setup = function() end, migrate = true },
    { setup = function() end, onProfile = "no" },
    { setup = function() end, charDefaults = 1 },
}) do
    assert(not pcall(engine.RegisterModule, engine, "Invalid", bad))
end
assert(not pcall(engine.RegisterModule, engine, "First", { setup = function() end }))
assert(not pcall(engine.RegisterModule, engine, "Profiles", { setup = function() end }))
fire(frame, "ADDON_LOADED", "AuroEngine")
state.combat = true
fire(frame, "PLAYER_LOGIN")
assert(table.concat(calls, ",") == "Second,Nested")
assert(first.status == "pending" and frame.events.PLAYER_REGEN_ENABLED)
state.combat = false
fire(frame, "PLAYER_REGEN_ENABLED")
assert(table.concat(calls, ",") == "Second,Nested,First")
assert(first.status == "ready" and not frame.events.PLAYER_REGEN_ENABLED)
assert(defaults.layout.x == 5 and first.store.profile.layout.x == 7)
assert(first.store.profile._version == 1)
fire(frame, "PLAYER_REGEN_ENABLED")
assert(#calls == 3)
local late = engine:RegisterModule("Late", { setup = function() calls[#calls + 1] = "Late" end,
    onProfile = function() end })
assert(late.status == "ready" and calls[4] == "Late")

-- Defaults are not written to disk, so a changed default reaches the profile.
state.logout()
local savedFirst = env.AuroEngineDB.namespaces.First.profiles.Default
assert(savedFirst.layout.x == 7 and savedFirst.layout.y == nil and savedFirst.enabled == nil)
local reloadEnv, reloadFrame, reloadEngine = start(env.AuroEngineDB)
local reloaded
reloadEngine:RegisterModule("First", { defaults = { enabled = false, layout = { x = 5, y = 20 } },
    setup = function(data) reloaded = data end })
login(reloadFrame)
assert(reloaded.enabled == false and reloaded.layout.x == 7 and reloaded.layout.y == 20)
assert(reloadEnv.AuroEngineDB.namespaces.First.profiles.Default.enabled == false)

-- Live profiles -------------------------------------------------------------------
env, frame, engine, state = start()
local applied = {}
local live = engine:RegisterModule("Live", { defaults = defaults,
    setup = function(data) applied[#applied + 1] = data end,
    onProfile = function(data) applied[#applied + 1] = data end })
login(frame)
applied[1].layout.x = 7
assert(engine:CreateProfile("Raid Healer"))
assert(engine.profileName == "Raid Healer" and env.AuroEngineDB.profileKeys[CHARACTER] == "Raid Healer")
assert(#applied == 2 and applied[2].layout.x == 5 and engine.settings == engine.ace.profile)
local fired
local stop = engine:On("ProfileChanged", function(name) fired = name end)
assert(engine:SetProfile("Default") and applied[3].layout.x == 7 and fired == "Default")
stop()
assert(engine:CreateProfile("Backup", true))
assert(engine.profileName == "Backup" and applied[#applied].layout.x == 7)
applied[#applied].layout.x = 99
assert(engine:SetProfile("Default") and applied[#applied].layout.x == 7)
assert(engine:CopyProfile("Backup") and applied[#applied].layout.x == 99)
assert(engine:ResetProfile() and applied[#applied].layout.x == 5)
assert(engine:ProfileExists("Backup") and engine:ProfileExists("Raid Healer"))
assert(table.concat(engine:GetProfiles(), ",") == "Backup,Default,Raid Healer")
for _, name in ipairs({ "Backup", "", " padded", "bad|name", string.rep("x", 51) }) do
    assert(not engine:CreateProfile(name))
end
assert(not engine:SetProfile("Missing") and not engine:CopyProfile("Missing") and not engine:CopyProfile("Default"))
state.combat = true
local ok, failure = engine:SetProfile("Backup")
assert(not ok and failure:find("combat", 1, true) and engine.profileName == "Default")
assert(not engine:CreateProfile("In Combat") and not engine:ResetProfile() and not engine:DeleteProfile("Backup"))
state.combat = false

-- Settings window rows for profiles.
local rows = engine:BuildProfileSettings()
engine:ValidateSettings(rows)
engine:ValidateSettings({ { type = "custom", label = "Picker", build = function() end, height = 40 } })
assert(not pcall(engine.ValidateSettings, engine, { { type = "custom", label = "Picker" } }),
    "a custom setting needs a build function")
assert(not pcall(engine.ValidateSettings, engine,
    { { type = "custom", label = "Picker", build = function() end, height = 0 } }))
assert(rows[2].type == "select" and rows[2].get() == "Default")
rows[2].set("Backup")
assert(engine.profileName == "Backup")
assert(engine:UseSharedProfile() and engine.profileName == "Default")

-- Commands.
env.SlashCmdList.AUROENGINE("profile new Tank")
assert(engine.profileName == "Tank" and lastOutput(state):find("created", 1, true))
env.SlashCmdList.AUROENGINE("profile use Default")
assert(engine.profileName == "Default")
env.SlashCmdList.AUROENGINE("profile list")
assert(lastOutput(state):find("Backup, Default, Raid Healer, Tank", 1, true))
env.SlashCmdList.AUROENGINE("profile use Missing")
assert(lastOutput(state):find("not found", 1, true))

-- Deleting: Default and the active profile are protected; users move to Default.
assert(not engine:DeleteProfile("Default") and not engine:CanDeleteProfile("Missing"))
assert(engine:SetProfile("Tank"))
assert(not engine:DeleteProfile("Tank"))
assert(engine:SetProfile("Default"))
env.AuroEngineDB.profileKeys["Other - Test Realm"] = "Backup"
env.AuroEngineDB.char["Other - Test Realm"] = { dualSpec = { enabled = true, shared = "Backup",
    profiles = { ["talent:2"] = "Backup" } } }
local allowed, references = engine:CanDeleteProfile("Backup")
assert(allowed and #references == 3)
-- Confirmations use AuroUI's own dialog; Cancel (or Escape) changes nothing.
env.SlashCmdList.AUROENGINE("profile delete Backup")
local dialog = env.AuroEngineDialog
assert(dialog:IsShown() and dialog.message:GetText():find("Other", 1, true) and dialog.accept:GetText() == "Delete")
dialog.cancel:Click()
assert(not dialog:IsShown() and engine:ProfileExists("Backup"))
env.SlashCmdList.AUROENGINE("profile delete Backup")
dialog:Hide()
assert(engine:ProfileExists("Backup"))
env.SlashCmdList.AUROENGINE("profile delete Backup")
dialog.accept:Click()
assert(not engine:ProfileExists("Backup") and lastOutput(state):find("deleted", 1, true))
assert(env.AuroEngineDB.profileKeys["Other - Test Realm"] == "Default")
local other = env.AuroEngineDB.char["Other - Test Realm"].dualSpec
assert(other.shared == "Default" and other.profiles["talent:2"] == "Default")
assert(not env.AuroEngineDB.namespaces.Live.profiles.Backup)
assert(engine:DeleteProfile("Tank", "Raid Healer"))
assert(not engine:DeleteProfile("Raid Healer", "Missing"))

-- Reset the whole profile from a command, after confirming.
applied[#applied].layout.x = 12
env.SlashCmdList.AUROENGINE("reset")
assert(env.AuroEngineDialog:IsShown() and env.AuroEngineDialog.title:GetText() == "Reset profile")
env.AuroEngineDialog.accept:Click()
assert(applied[#applied].layout.x == 5)

-- A second character starts on Default and can take its own profile.
state.logout()
local otherEnv, otherFrame, otherEngine, otherState = start(env.AuroEngineDB, false, "Other")
local otherApplied = {}
otherEngine:RegisterModule("Live", { defaults = defaults,
    setup = function(data) otherApplied[#otherApplied + 1] = data end,
    onProfile = function(data) otherApplied[#otherApplied + 1] = data end })
login(otherFrame)
assert(otherEngine.characterKey == "Other - Test Realm" and otherEngine.profileName == "Default")
otherApplied[1].layout.x = 33
assert(otherEngine:UseCharacterProfile())
assert(otherEngine.profileName == "Other - Test Realm" and otherApplied[#otherApplied].layout.x == 33)
assert(otherEnv.AuroEngineDB.profileKeys[CHARACTER] == "Default")
assert(otherEngine:UseSharedProfile() and otherEngine:UseCharacterProfile())
assert(otherEngine.profileName == "Other - Test Realm")
assert(#otherState.errors == 0)

-- A module that cannot switch live makes the switch wait for a reload.
env, frame, engine, state = start()
engine:RegisterModule("Static", { setup = function() end })
login(frame)
assert(engine:ProfileExists("Default") and not engine:ProfileExists("Later"))
local done, waiting = engine:CreateProfile("Later")
assert(done and waiting == "reload" and engine.profileName == "Default" and engine.pendingProfile == "Later")
assert(env.AuroEngineDB.profileKeys[CHARACTER] == "Later" and lastOutput(state):find("/reload", 1, true))
assert(not engine:CreateProfile("Copy", true))
local _, laterFrame, laterEngine = start(env.AuroEngineDB)
login(laterFrame)
assert(laterEngine.profileName == "Later")

-- Versions and migrations ---------------------------------------------------------
env, frame, engine, state = start()
local versioned = engine:RegisterModule("Versioned", { defaults = { size = 10 },
    setup = function(data) data.size = 4 end, onProfile = function() end })
login(frame)
assert(versioned.store.profile._version == 1)
state.logout()
local migrations = {}
local _, migrateFrame, migrateEngine = start(env.AuroEngineDB)
local migrated
migrateEngine:RegisterModule("Versioned", { version = 2, defaults = { size = 10, scale = 1 },
    migrate = function(data, from) migrations[#migrations + 1] = from; data.scale = data.size / 2 end,
    setup = function(data) migrated = data end, onProfile = function() end })
login(migrateFrame)
assert(migrations[1] == 1 and migrated.scale == 2 and migrated._version == 2)
assert(migrateEngine:CreateProfile("Fresh") and #migrations == 1)
assert(migrateEngine.modules.Versioned.store.profile._version == 2)
state.logout()
-- Settings saved by a newer module version are refused, not changed.
local _, newerFrame, newerEngine, newerState = start(env.AuroEngineDB)
local newer = newerEngine:RegisterModule("Versioned", { defaults = { size = 10 },
    setup = function() error("must not run") end })
env.AuroEngineDB.namespaces.Versioned.profiles[env.AuroEngineDB.profileKeys[CHARACTER]]._version = 3
login(newerFrame)
assert(newer.status == "failed" and newer.problem:find("newer", 1, true) and #newerState.errors == 0)

-- A saved value with the wrong type stops only that module, until it is reset.
env, frame, engine, state = start({ baseline = "AuroUI", schema = 1,
    namespaces = { Typed = { profiles = { Default = { layout = 1 } } } } })
local typedRuns = 0
local typed = engine:RegisterModule("Typed", { defaults = defaults, command = "typed", title = "Typed Things",
    setup = function() typedRuns = typedRuns + 1 end, onCommand = function() end })
engine:RegisterModule("Healthy", { setup = function() end })
-- Players see the title; name, title or command all find the module.
assert(engine:ModuleTitle("Typed") == "Typed Things" and engine:ModuleTitle("Healthy") == "Healthy")
assert(engine:FindModule("typed things") == "Typed" and engine:FindModule(" TYPED ") == "Typed")
assert(engine:FindModule("healthy") == "Healthy" and engine:FindModule("nothing") == nil)
assert(not pcall(engine.RegisterModule, engine, "Untitled", { title = "" }))
login(frame)
assert(typed.status == "failed" and typed.problem:find("Typed.layout", 1, true) and typedRuns == 0)
assert(engine.modules.Healthy.status == "ready" and #state.errors == 0)
assert(env.AuroEngineDB.namespaces.Typed.profiles.Default.layout == 1)
env.SlashCmdList.AUROENGINE("typed")
assert(lastOutput(state):find("/auro reset Typed", 1, true))
state.combat = true
assert(not engine:ResetModule("Typed"))
state.combat = false
env.SlashCmdList.AUROENGINE("reset typed")
assert(typed.status == "ready" and typedRuns == 1 and lastOutput(state):find("restored", 1, true))
assert(not engine:ResetModule("Missing"))

-- Dual spec -----------------------------------------------------------------------
local talents = { count = 2, active = 1 }
env, frame, engine, state = start(nil, false, nil, talents)
local profileCalls = {}
engine:RegisterModule("Live", { defaults = defaults, setup = function() end,
    onProfile = function() profileCalls[#profileCalls + 1] = engine.profileName end })
login(frame)
assert(engine.Spec:Active() == "talent:1" and #engine.Spec:Choices() == 2)
assert(engine:CreateProfile("Healer") and engine:CreateProfile("Damage") and engine:SetProfile("Default"))
local specEvents = {}
engine:On("SpecChanged", function(key) specEvents[#specEvents + 1] = key end)
assert(engine:SetDualSpecEnabled(true))
local dual = engine:GetDualSpec()
assert(dual.enabled and dual.shared == "Default" and dual.profiles["talent:1"] == "Default")
assert(not engine:SetSpecProfile("talent:9", "Damage") and not engine:SetSpecProfile("talent:2", "Missing"))
assert(engine:SetSpecProfile("talent:2", "Damage"))
local before = #profileCalls
changeTalents(state, 2)
assert(engine.profileName == "Damage" and #profileCalls == before + 1 and specEvents[1] == "talent:2")
assert(lastOutput(state):find("Talent group 2 is using profile Damage", 1, true))
-- Choosing a profile by hand while dual spec is on assigns it to this group.
assert(engine:SetProfile("Healer") and dual.profiles["talent:2"] == "Healer")
-- In combat the switch waits until combat ends.
state.combat = true
changeTalents(state, 1)
assert(engine.profileName == "Healer" and frame.events.PLAYER_REGEN_ENABLED)
state.combat = false
fire(frame, "PLAYER_REGEN_ENABLED")
assert(engine.profileName == "Default")
local rowsWithSpec = engine:BuildProfileSettings()
engine:ValidateSettings(rowsWithSpec)
assert(rowsWithSpec[#rowsWithSpec].label == "Talent group 2 profile")
assert(rowsWithSpec[#rowsWithSpec].get() == "Healer")
-- A mapped profile that was deleted is reported once and the current one kept.
changeTalents(state, 2)
assert(engine.profileName == "Healer")
assert(engine:SetProfile("Default") and dual.profiles["talent:1"] == "Default")
changeTalents(state, 1)
dual.profiles["talent:2"] = "Gone"
changeTalents(state, 2)
assert(engine.profileName == "Default" and lastOutput(state):find("no longer exists", 1, true))
dual.profiles["talent:2"] = "Healer"
changeTalents(state, 1)
changeTalents(state, 2)
assert(engine.profileName == "Healer")
state.logout()

-- At login the mapped profile is chosen before modules start.
local loginTalents = { count = 2, active = 2 }
local _, specFrame, specEngine, specState = start(env.AuroEngineDB, false, nil, loginTalents)
local setupProfile
specEngine:RegisterModule("Live", { defaults = defaults,
    setup = function() setupProfile = specEngine.profileName end, onProfile = function() end })
login(specFrame)
assert(setupProfile == "Healer" and specEngine.profileName == "Healer")
-- Talent data that arrives late switches live afterwards.
local lateTalents = { count = 2 }
local _, lateFrame, lateEngine, lateState = start(env.AuroEngineDB, false, nil, lateTalents)
lateEngine:RegisterModule("Live", { defaults = defaults, setup = function() end, onProfile = function() end })
login(lateFrame)
assert(lateEngine.profileName == "Healer")
changeTalents(lateState, 1)
assert(lateEngine.profileName == "Default")
assert(not lateEngine:SetDualSpecEnabled(true) or lateEngine:GetDualSpec().enabled)
-- Turning dual spec off returns to the profile from before it was on.
changeTalents(lateState, 2)
assert(lateEngine.profileName == "Healer")
assert(lateEngine:SetDualSpecEnabled(false) and lateEngine.profileName == "Default")
assert(not lateEngine:GetDualSpec().enabled and lateEngine:GetDualSpec().shared == nil)
-- Without talent data dual spec cannot be turned on yet.
lateTalents.active = nil
local refused, reason = lateEngine:SetDualSpecEnabled(true)
assert(not refused and reason:find("not loaded", 1, true))
assert(#specState.errors == 0 and #lateState.errors == 0 and #state.errors == 0)

-- Conflicts, failures and commands --------------------------------------------------
env, frame, engine, state = start()
engine:RegisterModule("Broken", { setup = function() error("startup failure") end })
engine:RegisterModule("Healthy", { setup = function() end })
login(frame)
assert(engine.modules.Broken.status == "failed" and engine.modules.Healthy.status == "ready")
assert(#state.errors == 1 and state.errors[1]:find("startup failure", 1, true))
local commandArgs
engine:RegisterModule("Commands", { command = "example", setup = function() end,
    onCommand = function(rest) commandArgs = rest end })
env.SlashCmdList.AUROENGINE("example test value")
assert(commandArgs == "test value")
-- ENG-11: /a<command> runs the same handler; a slash another addon owns is
-- left alone; a module can name its own shortcut or have none.
assert(env.SLASH_AUROUI_AEXAMPLE1 == "/aexample")
env.SlashCmdList.AUROUI_AEXAMPLE("  short value ")
assert(commandArgs == "short value")
env.SLASH_SOMEONEELSE1 = "/ATAKEN"
local taken = engine:RegisterModule("Taken", { command = "taken", setup = function() end, onCommand = function() end })
assert(taken.shortcut == "ataken" and taken.shortcutSlash == nil and env.SlashCmdList.AUROUI_ATAKEN == nil)
local named = engine:RegisterModule("Named", { command = "named", shortcut = "nm", setup = function() end,
    onCommand = function(rest) commandArgs = "named " .. rest end })
env.SlashCmdList.AUROUI_NM("x")
assert(commandArgs == "named x" and named.shortcutSlash == "/nm")
-- RegisterSlash: a module's own slash commands, each only when free.
local slashArgs
local took = engine:RegisterSlash("test_way", { "/ATAKEN", "/testway", "/testway2" }, function(rest) slashArgs = rest end)
assert(#took == 2 and took[1] == "/testway" and env.SLASH_AUROUI_TEST_WAY1 == "/testway"
    and env.SLASH_AUROUI_TEST_WAY2 == "/testway2")
env.SlashCmdList.AUROUI_TEST_WAY("  12 34 ")
assert(slashArgs == "12 34")
assert(not pcall(engine.RegisterSlash, engine, "test_way", { "/other" }, function() end), "one handler per key")
assert(#engine:RegisterSlash("test_none", { "/testway" }, function() end) == 0 and env.SlashCmdList.AUROUI_TEST_NONE == nil)
local quiet = engine:RegisterModule("Quiet", { command = "quiet", shortcut = false, setup = function() end,
    onCommand = function() end })
assert(quiet.shortcut == nil and env.SlashCmdList.AUROUI_AQUIET == nil)
assert(not pcall(engine.RegisterModule, engine, "Twin", { command = "twin", shortcut = "nm",
    setup = function() end, onCommand = function() end }))
assert(not pcall(engine.RegisterModule, engine, "Loose", { shortcut = "loose", setup = function() end }))
for _, command in ipairs({ "example", "profile", "reset", "db" }) do
    assert(not pcall(engine.RegisterModule, engine, "Reserved" .. command, {
        command = command, setup = function() end, onCommand = function() end }))
end
env.SlashCmdList.AUROENGINE("nonsense")
assert(lastOutput(state):find("unknown command", 1, true))

env, frame, engine, state = start()
state.loaded.OtherFrames = true
local didSetup = false
local conflict = engine:RegisterModule("Conflicted", {
    conflicts = { "OtherFrames" }, secure = true, setup = function() didSetup = true end,
})
local future = engine:RegisterModule("Future", { minApi = 999, setup = function() error("must not run") end })
local pausedEvent
engine:On("ModulePaused", function(name, addon) pausedEvent = name .. ":" .. addon end)
login(frame)
assert(conflict.status == "paused" and conflict.conflict == "OtherFrames" and not didSetup)
assert(pausedEvent == "Conflicted:OtherFrames", "other addons hear of the pause")
assert(future.status == "incompatible")
state.combat = true
env.SlashCmdList.AUROENGINE("allow Conflicted")
assert(conflict.status == "pending" and frame.events.PLAYER_REGEN_ENABLED and not didSetup)
state.combat = false
fire(frame, "PLAYER_REGEN_ENABLED")
assert(conflict.status == "ready" and didSetup)
assert(env.AuroEngineDB.char[CHARACTER].allowConflicts.Conflicted == true)
local _, againFrame, againEngine, againState = start(env.AuroEngineDB)
againState.loaded.OtherFrames = true
local again = againEngine:RegisterModule("Conflicted", { conflicts = { "OtherFrames" }, setup = function() end })
login(againFrame)
assert(again.status == "ready")

-- Combat deferral -------------------------------------------------------------------
env, frame, engine, state = start()
login(frame)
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

-- Engine events isolate listener errors.
local heard = {}
local removeBroken = engine:On("Example", function() error("listener failure") end)
engine:On("Example", function(value) heard[#heard + 1] = value end)
engine:Fire("Example", 42)
assert(heard[1] == 42 and state.errors[#state.errors]:find("listener failure", 1, true))
removeBroken()
-- Forever 1.60 has no GetActiveTalentGroup, GetNumTalentGroups or
-- GetSpecialization globals (/auro probe, 2026-12-13): the talent group
-- comes from C_SpecializationInfo instead.
do
    local modern = setmetatable({}, { __index = _G })
    modern._G = modern
    local group = 2
    modern.C_SpecializationInfo = {
        GetNumSpecGroups = function() return 2 end,
        GetActiveSpecGroup = function() return group end,
        GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return 65, "Holy" end,
    }
    local fired = {}
    local fake = { IsSecret = function() return false end, loggedIn = false,
        Fire = function(_, event, key) fired[#fired + 1] = { event, key } end }
    modern.CreateFrame = function()
        return { RegisterEvent = function() end, SetScript = function(self, _, fn) self.handler = fn end }
    end
    local chunk
    if setfenv then
        chunk = assert(loadfile("AuroEngine/Specialization.lua"))
        setfenv(chunk, modern)
    else
        chunk = assert(loadfile("AuroEngine/Specialization.lua", "t", modern))
    end
    chunk("AuroEngine", fake)
    assert(fake.Spec:Active() == "talent:2", "the talent group comes from C_SpecializationInfo")
    local choices = fake.Spec:Choices()
    assert(#choices == 2 and choices[2].value == "talent:2")
    fake.Spec:Refresh()
    group = 1
    fake.Spec:Refresh()
    assert(fired[2][1] == "SpecChanged" and fired[2][2] == "talent:1", "a switch is noticed")
    -- One talent group: the specialization is the key.
    modern.C_SpecializationInfo.GetNumSpecGroups = function() return 1 end
    assert(fake.Spec:Active() == "spec:65")
end
-- The first-login welcome: a guided start a few seconds after login, until
-- the account finishes or skips it; /auro welcome shows it again.
do
    local function welcomeStart(saved)
        local wEnv, wFrame, wEngine, wState = start(saved)
        local timers = {}
        wEnv.C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end }
        local switched = {}
        for _, name in ipairs({ "AuroOne", "AuroTwo" }) do
            wEngine:RegisterModule(name, { title = name:sub(5), enabledByDefault = false,
                setup = function() end, onProfile = function() end,
                onEnable = function() switched[#switched + 1] = name .. " on" end,
                onDisable = function() switched[#switched + 1] = name .. " off" end })
        end
        login(wFrame)
        return wEnv, wEngine, wState, timers, switched
    end
    local function runTimers(timers)
        for _, timer in ipairs(timers) do timer.fn() end
    end

    local wEnv, wEngine, wState, timers, switched = welcomeStart()
    assert(wEnv.AuroEngineWelcome == nil, "it waits for the loading screen")
    assert(#timers == 1 and timers[1].delay == wEngine.Welcome.DELAY)
    runTimers(timers)
    local welcome = wEnv.AuroEngineWelcome
    assert(welcome and welcome:IsShown(), "a new account sees the welcome after login")
    assert(welcome.message:GetText():find("Nothing is on yet", 1, true))
    assert(welcome.skip:IsShown() and not welcome.back:IsShown() and welcome.next:GetText() == "Start")

    -- Escape or the close button: not seen, so the next login shows it again.
    welcome:Hide()
    assert(not wEngine.Welcome:IsSeen())

    -- Step 1: modules, one by one and all at once, inside the welcome.
    wEngine.Welcome:Show()
    welcome.next:Click()
    local page = welcome.pages[2]
    assert(page:IsShown() and welcome.back:IsShown() and not welcome.skip:IsShown())
    assert(#page.toggles == 2 and not page.toggles[1].mark:IsShown())
    page.toggles[1]:Click()
    assert(wEngine:IsModuleEnabled("AuroOne") and switched[1] == "AuroOne on" and page.toggles[1].mark:IsShown())
    page.all:Click()
    assert(wEngine:IsModuleEnabled("AuroTwo") and switched[2] == "AuroTwo on" and #switched == 2)
    assert(page.toggles[2].mark:IsShown())
    assert(wState.output[#wState.output]:find("turned on 1 module", 1, true))
    page.none:Click()
    assert(not wEngine:IsModuleEnabled("AuroOne") and not wEngine:IsModuleEnabled("AuroTwo"))
    page.all:Click()

    -- Step 2: layouts, inside the welcome.
    welcome.next:Click()
    page = welcome.pages[3]
    assert(page:IsShown() and #page.choices == 3)
    assert(page.choices[1]:GetText():find("(in use)", 1, true))
    page.choices[2]:Click()
    assert(wEngine.Layout:GetActiveLayout() == "classic" and page.choices[2]:GetText():find("(in use)", 1, true))
    welcome.back:Click()
    assert(welcome.pages[2]:IsShown())
    welcome.next:Click()
    welcome.next:Click()

    -- Done: a summary, the guide link and settings.
    page = welcome.pages[4]
    assert(page:IsShown() and welcome.next:GetText() == "Done")
    assert(welcome.message:GetText():find("2 module(s) on, using the Blizzard Classic layout", 1, true))
    page.guide:Click()
    assert(wEnv.AuroEngineShare:IsShown() and wEnv.AuroEngineShare.text:GetText() == wEngine.Welcome.GUIDE_URL)
    assert(welcome:IsShown(), "the guide link leaves the welcome open")
    welcome.next:Click()
    assert(not welcome:IsShown() and wEngine.Welcome:IsSeen())
    local saved = wEnv.AuroEngineDB
    assert(saved.global.welcome.seen == true, "seen is saved account-wide")

    -- The next login on the same account stays quiet.
    local againEnv, againEngine, againState, againTimers = welcomeStart(saved)
    assert(#againTimers == 0 and not againEngine.Welcome:IsShown() and #againState.errors == 0)
    -- /auro welcome shows it again, from the start; Skip counts as seen.
    againEnv.SlashCmdList.AUROENGINE("welcome")
    local again = againEnv.AuroEngineWelcome
    assert(again:IsShown() and again.pages[1]:IsShown())
    again.skip:Click()
    assert(not again:IsShown())
    -- Open settings, from the last page.
    againEnv.SlashCmdList.AUROENGINE("welcome")
    again.next:Click(); again.next:Click(); again.next:Click()
    again.pages[4].settings:Click()
    assert(not again:IsShown() and againEnv.AuroEngineOptions:IsShown(), "settings open")
    -- Escape closes it like any AuroUI window.
    local special = false
    for _, name in ipairs(againEnv.UISpecialFrames) do special = special or name == "AuroEngineWelcome" end
    assert(special)

    -- /auro enable all and /auro disable all.
    againEnv.SlashCmdList.AUROENGINE("disable all")
    assert(not againEngine:IsModuleEnabled("AuroOne") and not againEngine:IsModuleEnabled("AuroTwo"))
    againEnv.SlashCmdList.AUROENGINE("enable all")
    assert(againEngine:IsModuleEnabled("AuroOne") and againEngine:IsModuleEnabled("AuroTwo"))
    assert(againState.output[#againState.output]:find("turned on 2 module", 1, true))
    againEnv.SlashCmdList.AUROENGINE("enable all")
    assert(againState.output[#againState.output]:find("already on", 1, true))
    againEnv.SlashCmdList.AUROENGINE("help")
    assert(table.concat(againState.output, "\n"):find("/auro welcome", 1, true))
end
print("AuroEngine: saved data, profiles, dual spec, lifecycle, combat deferral and commands passed")

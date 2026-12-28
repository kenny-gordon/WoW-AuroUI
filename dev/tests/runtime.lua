-- Loads the real TOCs on a Forever-like client and checks the module contract:
-- every installed module starts, turns on and off cleanly in and out of
-- combat, switches profiles live and leaks no globals.
-- Usage: lua dev/tests/runtime.lua engine|frames|bars|tips|click|maps|panel|chat|bags|plates|meter|alts|both (both: every module)
local env = setmetatable({}, { __index = _G })
env._G = env
env.strmatch = string.match
env.SlashCmdList = {}
env.GetTime = function() return 0 end
env.time = function() return 0 end
env.GetBuildInfo = function() return "1.60", "0", "", 16001 end
env.GetUnitName = function() return "Test Character" end
local combat = false
env.InCombatLockdown = function() return combat end
env.IsLoggedIn = function() return false end
env.geterrorhandler = function() return function(err) error(err, 0) end end
local function timer() return { Cancel = function() end } end
env.C_Timer = { After = function() end, NewTimer = timer, NewTicker = timer }
env.C_ChatInfo = { SendAddonMessage = function() return 0 end }
-- WoW APIs AceDB reads; the libraries themselves load from the TOC below.
dofile("dev/tests/support/libs.lua")(env)
-- A generic widget: the methods tests look at are real, getters return
-- plausible values, and any other method is accepted and ignored.
local frames = {}
-- Combat lockdown (support/lockdown.lua): protected frames, and frames that
-- hold them, refuse insecure changes in combat, as the client does.
local Lockdown = dofile("dev/tests/support/lockdown.lua")
local lockdown = Lockdown.new(function() return combat end)
local guarded = {}
for _, method in ipairs(Lockdown.GUARDED) do guarded[method] = true end
local getters = {
    GetFrameLevel = 1, GetWidth = 100, GetHeight = 20, GetEffectiveScale = 1, GetScale = 1,
    GetAlpha = 1, GetNumPoints = 0,
}
local widgetMeta = {}
widgetMeta.__index = function(_, key)
    if getters[key] then return function() return getters[key] end end
    if key == "GetCenter" then return function() return 500, 300 end end
    if key == "IsShown" or key == "IsVisible" then return function(self) return not self.hidden end end
    if guarded[key] then return function(self) lockdown:Guard(self, key) end end
    return function() end
end
local function widget(name, parent)
    local frame = setmetatable({ events = {}, scripts = {}, name = name, parent = parent }, widgetMeta)
    function frame:GetParent() return self.parent end
    function frame:SetParent(newParent)
        lockdown:Guard(self, "SetParent")
        lockdown:Adopt(self, newParent)
        self.parent = newParent
    end
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:RegisterUnitEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:UnregisterAllEvents() self.events = {} end
    function frame:SetScript(script, fn) self.scripts[script] = fn end
    function frame:GetScript(script) return self.scripts[script] end
    function frame:HookScript(script, fn) self.scripts[script] = fn end
    function frame:Show() lockdown:Guard(self, "Show"); self.hidden = false end
    function frame:Hide() lockdown:Guard(self, "Hide"); self.hidden = true end
    function frame:SetText(text) self.text = text end
    function frame:GetText() return self.text end
    function frame:CreateTexture() return widget(nil, self) end
    function frame:CreateFontString() return widget(nil, self) end
    function frame:CreateAnimationGroup() return widget(nil, self) end
    function frame:CreateAnimation() return widget(nil, self) end
    lockdown:Adopt(frame, parent)
    return frame
end
env.CreateFrame = function(_, name, parent, template)
    lockdown:GuardCreate(template)
    local frame = widget(name, parent)
    if Lockdown.isSecureTemplate(template) then lockdown:Protect(frame, template) end
    if name then env[name] = frame end
    frames[#frames + 1] = frame
    return frame
end
env.UIParent = widget("UIParent")
env.Minimap = widget("Minimap")
env.GameTooltip = widget("GameTooltip")
env.UISpecialFrames = {}
env.RegisterUnitWatch = function() end
env.UnregisterUnitWatch = function() end
env.RegisterStateDriver = function(frame) lockdown:Guard(frame, "RegisterStateDriver") end
env.UnregisterStateDriver = function(frame) lockdown:Guard(frame, "UnregisterStateDriver") end
-- No other addon is loaded (module conflict lists).
env.C_AddOns = { IsAddOnLoaded = function() return false end }
env.RAID_CLASS_COLORS, env.FACTION_BAR_COLORS, env.PowerBarColor = {}, {}, {}
-- Unit queries for a solo player with no cast in progress.
env.UnitExists = function(unit) return unit == "player" end
env.UnitName = function() return "Test Character" end
env.UnitHealth, env.UnitHealthMax = function() return 100 end, function() return 100 end
env.UnitPower, env.UnitPowerMax = function() return 50 end, function() return 100 end
env.UnitPowerType = function() return 0, "MANA" end
env.UnitIsPlayer = function(unit) return unit == "player" end
env.UnitIsConnected = function() return true end
for _, query in ipairs({ "UnitIsDeadOrGhost", "UnitIsFeignDeath", "UnitIsGhost", "UnitIsTapDenied" }) do
    env[query] = function() return false end
end
env.UnitReaction = function() return 5 end
env.UnitCastingInfo, env.UnitChannelInfo = function() end, function() end
env.UnitCastingDuration, env.UnitChannelDuration = function() end, function() end
env.GetRaidTargetIndex = function() end
env.hooksecurefunc = function(owner, name, hook)
    local original = owner[name]
    owner[name] = function(...)
        local result = original(...)
        hook(...)
        return result
    end
end

local engine = {}
local function loadLua(path, addon, namespace)
    local chunk
    if setfenv then
        chunk = assert(loadfile(path))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile(path, "t", env))
    end
    chunk(addon, namespace)
end

local function loadToc(addon, namespace)
    local toc = assert(io.open(addon .. "/" .. addon .. ".toc", "r"))
    for line in toc:lines() do
        local entry = line:match("^%s*([^#%s].-)%s*$")
        if entry then
            local path = addon .. "/" .. entry:gsub("\\", "/")
            if path:match("%.xml$") then
                local xml = assert(io.open(path, "r"))
                local contents = xml:read("*a")
                xml:close()
                local directory = assert(path:match("^(.*)/"))
                local count = 0
                for file in contents:gmatch('<Script%s+file="([^"]+)"') do
                    loadLua(directory .. "/" .. file:gsub("\\", "/"), addon, namespace)
                    count = count + 1
                end
                assert(count > 0, "XML has no Lua files: " .. path)
            else
                loadLua(path, addon, namespace)
            end
        end
    end
    toc:close()
end
local function snapshot()
    local keys = {}
    for key in pairs(env) do keys[key] = true end
    return keys
end
local mode = arg[1] or "both"
assert(mode == "engine" or mode == "frames" or mode == "bars" or mode == "tips" or mode == "click" or mode == "maps"
    or mode == "panel" or mode == "chat" or mode == "bags" or mode == "plates" or mode == "meter" or mode == "alts"
    or mode == "fishing" or mode == "guild" or mode == "nav" or mode == "both",
    "unknown configuration")
loadToc("AuroEngine", engine)
-- Modules may add named frames; any other new global is a leak. AuroClick
-- owns two shared interfaces: its own table and the standard ClickCastFrames.
-- AuroMaps defines the standard GetMinimapShape only while it is on.
-- AuroNavigation's key binding (Bindings.xml) calls one function and names
-- itself in two BINDING_ strings.
local ALLOWED = { AuroClick = { AuroClick = true, ClickCastFrames = true },
    AuroNavigation = { AuroNavigation_FollowTarget = true, BINDING_HEADER_AURONAVIGATION = true,
        BINDING_NAME_AURONAVIGATION_FOLLOW_TARGET = true } }
local function loadModule(addon)
    local before = snapshot()
    loadToc(addon, {})
    for key in pairs(env) do
        if not before[key] and not (type(env[key]) == "table" and env[key].name == key)
            and not (ALLOWED[addon] and ALLOWED[addon][key]) then
            error(addon .. " leaked the global " .. tostring(key), 0)
        end
    end
end
if mode == "frames" or mode == "both" then loadModule("AuroFrames") end
if mode == "bars" or mode == "both" then loadModule("AuroBars") end
if mode == "tips" or mode == "both" then loadModule("AuroTips") end
if mode == "click" or mode == "both" then loadModule("AuroClick") end
if mode == "maps" or mode == "both" then loadModule("AuroMaps") end
if mode == "panel" or mode == "both" then loadModule("AuroPanel") end
if mode == "chat" or mode == "both" then loadModule("AuroChat") end
if mode == "bags" or mode == "both" then loadModule("AuroBags") end
if mode == "plates" or mode == "both" then loadModule("AuroPlates") end
if mode == "meter" or mode == "both" then loadModule("AuroMeter") end
if mode == "alts" or mode == "both" then loadModule("AuroAlts") end
if mode == "fishing" or mode == "both" then loadModule("AuroFishing") end
if mode == "guild" or mode == "both" then loadModule("AuroGuild") end
if mode == "nav" or mode == "both" then loadModule("AuroNavigation") end

for _, name in ipairs({ "AuroThrottle", "AuroComm", "AuroCodec", "AuroEvents", "AuroClient" }) do
    assert(env.LibStub(name .. "-1.0"), name .. " did not load")
end
assert(env.LibStub("AuroClient-1.0").Client.isForever)
for _, frame in ipairs(frames) do
    if frame.events.ADDON_LOADED then frame.scripts.OnEvent(frame, "ADDON_LOADED", "AuroEngine") end
end
for _, frame in ipairs(frames) do
    if frame.events.PLAYER_LOGIN then frame.scripts.OnEvent(frame, "PLAYER_LOGIN") end
end
assert(engine.loggedIn and env.AuroEngineDB == engine.db)
assert((engine.modules.AuroFrames ~= nil) == (mode == "frames" or mode == "both"))
assert((engine.modules.AuroBars ~= nil) == (mode == "bars" or mode == "both"))
assert((engine.modules.AuroTips ~= nil) == (mode == "tips" or mode == "both"))
assert((engine.modules.AuroClick ~= nil) == (mode == "click" or mode == "both"))
assert((engine.modules.AuroMaps ~= nil) == (mode == "maps" or mode == "both"))
assert((engine.modules.AuroPanel ~= nil) == (mode == "panel" or mode == "both"))
assert((engine.modules.AuroChat ~= nil) == (mode == "chat" or mode == "both"))
assert((engine.modules.AuroBags ~= nil) == (mode == "bags" or mode == "both"))
assert((engine.modules.AuroPlates ~= nil) == (mode == "plates" or mode == "both"))
assert((engine.modules.AuroMeter ~= nil) == (mode == "meter" or mode == "both"))
assert((engine.modules.AuroAlts ~= nil) == (mode == "alts" or mode == "both"))
assert((engine.modules.AuroFishing ~= nil) == (mode == "fishing" or mode == "both"))
assert((engine.modules.AuroGuild ~= nil) == (mode == "guild" or mode == "both"))
assert((engine.modules.AuroNavigation ~= nil) == (mode == "nav" or mode == "both"))
for _, module in ipairs(engine:GetModules()) do assert(module.status == "ready") end
assert(env.LibStub("AceDB-3.0") and env.LibStub("CallbackHandler-1.0") and engine.ace)
local function fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end

-- The module contract.
local afterLogin = snapshot()
for _, module in ipairs(engine:GetModules()) do
    local name = module.name
    assert(module.options.onProfile and module.options.onEnable and module.options.onDisable,
        name .. " must switch profiles live and turn on and off without /reload")
    for _ = 1, 2 do
        assert(engine:SetModuleEnabled(name, true) and module.active, name .. " did not turn on")
        local ok, state = engine:SetModuleEnabled(name, false)
        assert(ok and state ~= "reload" and not module.active and module.owned == nil, name .. " did not turn off")
    end
    -- In combat a secure module waits; every module ends up in the wanted state.
    combat = true
    local ok, state = engine:SetModuleEnabled(name, true)
    assert(ok, name .. " refused to turn on in combat")
    if module.options.secure then assert(state == "combat" and not module.active) end
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(module.active, name .. " did not turn on after combat")
    combat = true
    engine:SetModuleEnabled(name, false)
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(not module.active and module.owned == nil, name .. " did not turn off after combat")
    -- On/off follows the profile.
    assert(engine:SetModuleEnabled(name, true))
    assert(engine:CreateProfile("Contract") and not module.active, name .. " stayed on in a new profile")
    assert(engine:SetProfile("Default") and module.active, name .. " did not come back on")
    assert(engine:DeleteProfile("Contract"))
    assert(engine:SetModuleEnabled(name, false))
end
for key in pairs(env) do
    assert(afterLogin[key] or (type(env[key]) == "table" and env[key].name == key),
        "leaked the global " .. tostring(key) .. " while running")
end

-- Every installed module switches profiles live, alone or together.
assert(engine:CreateProfile("Runtime") and engine.profileName == "Runtime" and not engine.pendingProfile)
assert(engine:SetProfile("Default") and engine.profileName == "Default")
for _, module in ipairs(engine:GetModules()) do assert(module.status == "ready") end

-- Readability presets: Comfortable is every module's default, and both presets
-- apply every size they list.
if mode == "both" then
    local Readability = engine.Readability
    for _, module in ipairs(engine:GetModules()) do assert(engine:SetModuleEnabled(module.name, true)) end
    local listed = 0
    for _, module in ipairs(Readability:Participants()) do
        for key, value in pairs(module.options.readability.comfortable) do
            listed = listed + 1
            assert(engine:GetOption(module.name, key) == value, module.name .. "." .. key .. " is not the default")
            assert(module.options.readability.compact[key], module.name .. "." .. key .. " has no compact size")
        end
    end
    assert(#Readability:Participants() == 5 and listed > 0)
    assert(Readability:Apply("compact") == listed, "Compact did not set every size")
    for _, module in ipairs(Readability:Participants()) do
        for key, value in pairs(module.options.readability.compact) do
            assert(engine:GetOption(module.name, key) == value, module.name .. "." .. key .. " is not compact")
        end
    end
    assert(Readability:Summary("compact"):find("buttons 32", 1, true))
    combat = true
    assert(not Readability:Apply("comfortable"), "a preset applied in combat")
    combat = false
    assert(Readability:Apply("comfortable") == listed and engine:GetOption("AuroBars", "buttonSize") == 40)
    assert(not Readability:Apply("huge"))
    -- /auro report checks every listed size against the module's settings.
    local checked, problems = Readability:Check()
    assert(checked == 5 and #problems == 0, problems[1])
    local sizes = engine.modules.AuroBars.options.readability
    sizes.compact.buttonSize, sizes.compact.noSuchSize = 900, 1
    checked, problems = Readability:Check()
    assert(#problems == 2, "expected an out of range and an unknown size")
    local report = table.concat((engine.Diagnostics:CheckModules()), "\n")
    assert(report:find("[FAIL] AuroEngine: Readability preset: AuroBars compact: ", 1, true))
    sizes.compact.buttonSize, sizes.compact.noSuchSize = 32, nil
    assert(#select(2, Readability:Check()) == 0)
    for _, module in ipairs(engine:GetModules()) do assert(engine:SetModuleEnabled(module.name, false)) end
end
-- Self-checks and the report code (Report.lua): every module's self-test runs
-- and is recorded, the code round-trips, and a damaged code is refused.
if mode == "both" then
    local Checks, Report = engine.Checks, engine.Report
    Checks:Clear()
    for _, module in ipairs(engine:GetModules()) do assert(engine:SetModuleEnabled(module.name, true)) end
    combat = true
    assert(not Checks:Run("combat"), "self-checks ran in combat")
    combat = false
    assert(Checks:Run("login"))
    local store = Checks:Store()
    for _, module in ipairs(engine:GetModules()) do
        local entry = store[module.name .. ":running"]
        assert(entry and entry.p == 1 and entry.f == 0 and entry.at.solo and entry.at.world, module.name .. " not recorded")
    end
    assert(store["AuroBags:test:The bag window is built."], "a module's self-test line was not recorded")
    assert(store["AuroEngine:run:login"])
    -- A Blizzard frame on top of one of AuroUI's movable frames is noticed, and so is it leaving.
    local owner = engine:GetModules()[1].name
    local box = { x = 0, y = 0 }
    engine.Layout:Register(owner, "overlapTest", { label = "Test box", default = { x = 0, y = 0 },
        get = function() return box end, size = function() return 100, 100 end, apply = function() end })
    local parent = env.UIParent
    local width, height = parent:GetWidth(), parent:GetHeight()
    local rect = { width / 2 - 20, height / 2 - 20, 40, 40 }
    env.DurabilityFrame = { IsVisible = function() return true end, GetEffectiveScale = function() return 1 end,
        GetRect = function() return rect[1], rect[2], rect[3], rect[4] end }
    Checks:Overlaps()
    local overlap = assert(store["AuroEngine:overlap:DurabilityFrame"])
    assert(overlap.w == 1 and overlap.d:find("The armor damage figure covers ", 1, true), overlap.d)
    rect[1] = 1e6
    Checks:Overlaps()
    assert(store["AuroEngine:overlap:DurabilityFrame"].p == 1)
    env.DurabilityFrame = nil
    -- A later loot roll counts too, also when the first is gone.
    rect[1] = width / 2 - 20
    env.GroupLootFrame3 = { IsVisible = function() return true end, GetEffectiveScale = function() return 1 end,
        GetRect = function() return rect[1], rect[2], rect[3], rect[4] end }
    Checks:Overlaps()
    assert(store["AuroEngine:overlap:GroupLootFrame3"].w == 1)
    -- A window that is closed is not covered. Off to the side, where nothing else of AuroUI's is.
    local spec, open = engine.Layout:GetEntry(owner .. ":overlapTest").spec, true
    spec.isOpen = function() return open end
    box.x, rect[1] = 5000, width / 2 + 4980
    Checks:Overlaps()
    local loot = store["AuroEngine:overlap:GroupLootFrame3"]
    assert(loot.w == 2 and loot.d == "A loot roll covers Test box.", loot.d)
    open = false
    Checks:Overlaps()
    assert(loot.w == 2 and loot.p == 1, "a closed window was counted")
    box.x = 0
    env.GroupLootFrame3 = nil
    -- The run leaves a snapshot in the saved log for dev/tools/report.lua --saved.
    local snapshot = env.AuroEngineLog.snapshot
    assert(snapshot and snapshot.version == engine.version and #snapshot.modules == #engine:GetModules()
        and snapshot.client.interface == 16001 and not snapshot.settings)
    -- Engine events and /auro commands that ran are evidence.
    env.SlashCmdList.AUROENGINE("grid")
    env.SlashCmdList.AUROENGINE("version")
    assert(store["AuroEngine:command:/auro grid"] and store["AuroEngine:command:/auro version"])
    assert(engine:SetModuleEnabled("AuroBags", false) and engine:SetModuleEnabled("AuroBags", true))
    assert(store["AuroEngine:event:ModuleEnabled AuroBags"] and store["AuroEngine:event:ModuleDisabled AuroBags"])
    -- A module's next word is kept only when it is a common verb, never a name.
    local nav = engine:GetModuleByCommand("nav") and "nav"
    if nav then
        env.SlashCmdList.AUROENGINE("nav Somebody")
        for key in pairs(store) do assert(not key:lower():find("somebody"), "a player name was recorded: " .. key) end
    end
    assert(engine:Verify("AuroBags", "custom.check", false, "it broke") and store["AuroBags:custom.check"].d == "it broke")
    engine.Log:Error("AuroBags", "lua.error", "AuroBags/Core.lua:1: boom", "stack line")

    local code = assert(Report:Build())
    assert(code:sub(1, #Report.PREFIX) == Report.PREFIX and not code:find("%s"))
    local value = assert(Report:Read(code))
    assert(value.version == engine.version and value.client.build == "0" and value.client.interface == 16001)
    assert(#value.modules == #engine:GetModules() and value.profile == "shared Default")
    assert(value.checks["AuroBags:custom.check"].f == 1 and value.checks["AuroBags:running"].p >= 1)
    assert(value.problems[1].message == "AuroBags/Core.lua:1: boom")
    assert(type(value.settings.engine) == "table" and type(value.addons) == "table")
    assert(value.actions["AuroEngine / report.code"] == nil, "the code counted itself before it was made")
    -- A cut or edited code is refused; a profile string is not a report code.
    assert(not Report:Read(code:sub(1, -5)))
    assert(not Report:Read(code:sub(1, 20) .. "A" .. code:sub(22)))
    local _, problem = Report:Read(assert(engine:ExportProfile()))
    assert(problem:find("not an AuroUI report code", 1, true), problem)
    env.SlashCmdList.AUROENGINE("report clear")
    assert(Checks:Store()["AuroBags:custom.check"] == nil and Checks:Store()["AuroEngine:command:/auro report clear"])
    for _, module in ipairs(engine:GetModules()) do assert(engine:SetModuleEnabled(module.name, false)) end
end
print("AuroUI: " .. mode .. " TOCs, embedded libraries, Forever startup and module contract passed")

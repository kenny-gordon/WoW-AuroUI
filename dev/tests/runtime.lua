local env = setmetatable({}, { __index = _G })
env._G = env
env.strmatch = string.match
env.SlashCmdList = {}
env.GetTime = function() return 0 end
env.time = function() return 0 end
env.GetBuildInfo = function() return "1.60", "0", "", 16001 end
env.GetUnitName = function() return "Test Character" end
env.InCombatLockdown = function() return false end
env.IsLoggedIn = function() return false end
env.geterrorhandler = function() return function(err) error(err, 0) end end
env.C_Timer = { After = function() end }
env.C_ChatInfo = { SendAddonMessage = function() return 0 end }
-- WoW APIs AceDB reads; the libraries themselves load from the TOC below.
dofile("dev/tests/support/libs.lua")(env)
local frames = {}
env.CreateFrame = function()
    local frame = { events = {}, scripts = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    function frame:Show() end
    function frame:Hide() end
    frames[#frames + 1] = frame
    return frame
end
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
local mode = arg[1] or "both"
assert(mode == "engine" or mode == "frames" or mode == "bars" or mode == "both", "unknown configuration")
loadToc("AuroEngine", engine)
if mode == "frames" or mode == "both" then loadToc("AuroFrames", {}) end
if mode == "bars" or mode == "both" then loadToc("AuroBars", {}) end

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
for _, module in ipairs(engine:GetModules()) do assert(module.status == "ready") end
assert(env.LibStub("AceDB-3.0") and env.LibStub("CallbackHandler-1.0") and engine.ace)
-- Every installed module switches profiles live, alone or together.
assert(engine:CreateProfile("Runtime") and engine.profileName == "Runtime" and not engine.pendingProfile)
assert(engine:SetProfile("Default") and engine.profileName == "Default")
for _, module in ipairs(engine:GetModules()) do assert(module.status == "ready") end
print("AuroUI: " .. mode .. " TOCs, embedded libraries and Forever startup passed")

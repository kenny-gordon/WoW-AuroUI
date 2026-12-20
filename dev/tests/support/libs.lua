-- Loads AuroEngine's real embedded libraries (LibStub, CallbackHandler-1.0,
-- AceDB-3.0, LibSharedMedia-3.0, LibDataBroker-1.1, LibDBIcon-1.0, LibDeflate
-- and LibAuro) into a test environment and supplies the WoW APIs they read.
-- Usage: local libs = dofile("dev/tests/support/libs.lua")(env, { name = "Test Character" })
-- libs.LibStub is the real LibStub; libs.logout() runs AceDB's logout cleanup.

-- bit.band (both = true) or bit.bor of two non-negative numbers, in plain
-- arithmetic so the tests run on Lua 5.1 (the game's) and 5.4.
local function bitwise(a, b, both)
    a, b = math.floor(a), math.floor(b)
    local result, place = 0, 1
    while a > 0 or b > 0 do
        local x, y = a % 2, b % 2
        if (both and x + y == 2) or (not both and x + y > 0) then result = result + place end
        a, b, place = (a - x) / 2, (b - y) / 2, place * 2
    end
    return result
end
return function(env, options)
    options = options or {}
    local function default(name, value)
        if rawget(env, name) == nil then env[name] = value end
    end
    default("UnitNameUnmodified", function() return options.name or "Test Character" end)
    default("GetRealmName", function() return options.realm or "Test Realm" end)
    default("UnitClass", function() return "Mage", "MAGE" end)
    default("UnitRace", function() return "Human", "Human" end)
    default("UnitFactionGroup", function() return "Alliance" end)
    default("GetLocale", function() return "enUS" end)
    default("GetCurrentRegion", function() return 1 end)
    default("GetCurrentRegionName", function() return "US" end)
    -- Lua 5.1 globals the libraries read (the tests run on Lua 5.4).
    default("getfenv", function() return env end)
    default("bit", { band = function(a, b) return bitwise(a, b, true) end,
        bor = function(a, b) return bitwise(a, b, false) end })
    default("C_UIFileAsset", { IsKnownFile = function(path) return type(path) == "string" end })
    default("strmatch", string.match)
    default("tinsert", table.insert)
    default("tremove", table.remove)
    default("wipe", function(t) for k in pairs(t) do t[k] = nil end return t end)
    default("strlenutf8", function(text) return #text end)
    default("GetTime", function() return 0 end)
    default("time", os.time)
    default("GetBuildInfo", function() return "1.60", "0", "", 16001 end)
    default("C_Timer", { After = function() end })
    default("C_ChatInfo", { SendAddonMessage = function() return 0 end })
    default("securecallfunction", function(fn, ...)
        local ok, failure = pcall(fn, ...)
        if not ok then env.geterrorhandler()(failure) end
    end)

    -- Libraries see the test's globals, but their own LibStub and frame stay private.
    local libEnv = setmetatable({}, { __index = env })
    libEnv._G = libEnv
    -- LibDBIcon hooks the minimap as it loads; tests give it a private stand-in.
    libEnv.Minimap = { HookScript = function() end }
    local frames = {}
    libEnv.CreateFrame = function()
        local frame = {}
        function frame:RegisterEvent() end
        function frame:UnregisterEvent() end
        function frame:SetScript(_, handler) self.handler = handler end
        function frame:Show() end
        function frame:Hide() end
        frames[#frames + 1] = frame
        return frame
    end
    local paths = {
        "AuroEngine/Libs/LibAuro/LibStub/LibStub.lua",
        "AuroEngine/Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
        "AuroEngine/Libs/AceDB-3.0/AceDB-3.0.lua",
        "AuroEngine/Libs/LibSharedMedia-3.0/LibSharedMedia-3.0.lua",
        "AuroEngine/Libs/LibDataBroker-1.1/LibDataBroker-1.1.lua",
        "AuroEngine/Libs/LibDBIcon-1.0/LibDBIcon-1.0.lua",
        "AuroEngine/Libs/LibDeflate/LibDeflate.lua",
    }
    for _, name in ipairs({ "AuroThrottle", "AuroComm", "AuroCodec", "AuroEvents", "AuroClient" }) do
        paths[#paths + 1] = "AuroEngine/Libs/LibAuro/" .. name .. "-1.0/" .. name .. "-1.0.lua"
    end
    for _, path in ipairs(paths) do
        local chunk
        if setfenv then
            chunk = assert(loadfile(path))
            setfenv(chunk, libEnv)
        else
            chunk = assert(loadfile(path, "t", libEnv))
        end
        chunk()
    end
    return {
        LibStub = libEnv.LibStub,
        logout = function() frames[1].handler(frames[1], "PLAYER_LOGOUT") end,
    }
end

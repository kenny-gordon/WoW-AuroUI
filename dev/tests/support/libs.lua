-- Loads AuroEngine's real embedded libraries (LibStub, CallbackHandler-1.0,
-- AceDB-3.0) into a test environment and supplies the WoW APIs they read.
-- Usage: local libs = dofile("dev/tests/support/libs.lua")(env, { name = "Test Character" })
-- libs.LibStub is the real LibStub; libs.logout() runs AceDB's logout cleanup.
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
    default("strmatch", string.match)
    default("tinsert", table.insert)
    default("tremove", table.remove)
    default("wipe", function(t) for k in pairs(t) do t[k] = nil end return t end)
    default("strlenutf8", function(text) return #text end)
    default("securecallfunction", function(fn, ...)
        local ok, failure = pcall(fn, ...)
        if not ok then env.geterrorhandler()(failure) end
    end)

    -- Libraries see the test's globals, but their own LibStub and frame stay private.
    local libEnv = setmetatable({}, { __index = env })
    libEnv._G = libEnv
    local aceFrame = {}
    function aceFrame:RegisterEvent() end
    function aceFrame:UnregisterEvent() end
    function aceFrame:SetScript(_, handler) self.handler = handler end
    libEnv.CreateFrame = function() return aceFrame end
    for _, path in ipairs({
        "AuroEngine/Libs/LibAuro/LibStub/LibStub.lua",
        "AuroEngine/Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
        "AuroEngine/Libs/AceDB-3.0/AceDB-3.0.lua",
    }) do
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
        logout = function() aceFrame.handler(aceFrame, "PLAYER_LOGOUT") end,
    }
end

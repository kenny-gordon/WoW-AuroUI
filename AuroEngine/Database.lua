-- Saved data on AceDB-3.0. AuroEngineDB carries a baseline marker and schema;
-- the engine keeps its own settings at the AceDB root and each module gets a
-- namespace with profile, char and global scopes. Defaults are never written
-- to disk, so improved defaults reach existing profiles.
local _, engine = ...

local BASELINE, SCHEMA = "AuroUI", 1
engine.DEFAULT_PROFILE = "Default"

local engineDefaults = {
    profile = {
        appearance = { palette = "charcoal", accent = "gold", opacity = 1 },
        -- ENG-92: Blizzard's shared fonts in the suite font.
        blizzardFonts = false,
        layout = { grid = false, gridSize = 32, gridOpacity = 1, snap = false, align = true, preset = "aurochs", versions = {} },
        modules = {},
    },
    char = {
        allowConflicts = {},
        dualSpec = { enabled = false, profiles = {} },
    },
    global = {
        profiles = { Default = true },
        -- The settings window's size, position and advanced toggle (per account).
        window = { width = 860, height = 600, advanced = false },
        -- The minimap button (LibDBIcon reads and writes this table).
        launcher = { hide = false },
        -- The first-login welcome (Welcome.lua): seen once per account.
        welcome = { seen = false },
    },
}

local function fail(message)
    engine.dbError = message
    return nil, message
end

function engine:InitializeDatabase()
    if self.ace then return true end
    if self.dbError then return nil, self.dbError end
    local saved = AuroEngineDB
    if saved ~= nil and type(saved) ~= "table" then
        return fail("saved settings are unreadable, so AuroUI did not start. They have not been changed.")
    end
    if saved == nil or next(saved) == nil then
        saved = {}
    elseif saved.baseline == nil then
        saved = {}
        print("AuroUI: settings from an earlier development build were reset to the new format.")
    elseif saved.baseline ~= BASELINE then
        return fail("saved settings are in an unknown format, so AuroUI did not start. They have not been changed.")
    elseif type(saved.schema) ~= "number" or saved.schema % 1 ~= 0 or saved.schema < 1 then
        return fail("saved settings have an invalid version, so AuroUI did not start. They have not been changed.")
    elseif saved.schema > SCHEMA then
        return fail("saved settings come from a newer AuroUI (format " .. saved.schema
            .. "). Install that version again; your settings have not been changed.")
    end
    for _, key in ipairs({ "profiles", "profileKeys", "char", "global", "namespaces", "probe" }) do
        if saved[key] ~= nil and type(saved[key]) ~= "table" then
            return fail("saved settings are damaged (" .. key .. "), so AuroUI did not start."
                .. " They have not been changed.")
        end
    end
    local AceDB = LibStub and LibStub("AceDB-3.0", true)
    if not AceDB then return fail("AceDB-3.0 is missing. Reinstall AuroEngine.") end
    local ok, ace = pcall(AceDB.New, AceDB, saved, engineDefaults, true)
    if not ok then return fail("could not open saved settings: " .. tostring(ace)) end

    saved.baseline, saved.schema = BASELINE, SCHEMA
    -- Persistence canary: a count carried over from earlier sessions proves
    -- the client writes saved variables back.
    self.priorSessions = saved.probe and tonumber(saved.probe.sessions) or 0
    saved.probe = { sessions = self.priorSessions + 1 }
    AuroEngineDB = saved
    self.db, self.ace = saved, ace
    self.characterKey = ace.keys.char
    self.profileName = ace:GetCurrentProfile()
    ace.global.profiles[self.profileName] = true
    -- Development builds kept the last /auro probe here; it is not kept now.
    ace.global.probe = nil
    self.settings, self.charSettings = ace.profile, ace.char
    return true
end

-- Each module's namespace: store.profile, store.char and store.global.
function engine:GetModuleStore(module)
    assert(self.ace, "AuroEngine: database is not initialized.")
    if module.store then return module.store end
    local options = module.options
    module.store = self.ace:GetNamespace(module.name, true) or self.ace:RegisterNamespace(module.name, {
        profile = options.defaults, char = options.charDefaults, global = options.globalDefaults,
    })
    return module.store
end

local function checkTypes(saved, defaults, path)
    for key, value in pairs(defaults) do
        local existing = rawget(saved, key)
        if existing ~= nil then
            local label = path .. "." .. tostring(key)
            if type(existing) ~= type(value) then return label end
            if type(value) == "table" then
                local bad = checkTypes(existing, value, label)
                if bad then return bad end
            end
        end
    end
end

-- Runs a module's migrations for the active profile and checks saved types.
-- Returns the profile table, or nil and a message for the player.
function engine:PrepareModuleData(module)
    local store, options = self:GetModuleStore(module), module.options
    local raw = store.sv.profiles and store.sv.profiles[store.keys.profile]
    local fresh = raw == nil or next(raw) == nil
    local data = store.profile
    local version = options.version or 1
    if fresh then
        data._version = version
    else
        local from = data._version or 1
        if type(from) ~= "number" or from % 1 ~= 0 or from < 1 then
            return nil, module.name .. " has an invalid settings version. Use /auro reset " .. module.name
                .. " to restore its defaults."
        end
        if from > version then
            return nil, module.name .. " settings were saved by a newer version of " .. module.name
                .. ". Update it; the settings have not been changed."
        end
        if from < version then
            if options.migrate then options.migrate(data, from) end
            data._version = version
        end
    end
    local bad = checkTypes(data, options.defaults or {}, module.name)
    if bad then
        return nil, "the saved setting " .. bad .. " has the wrong type, so " .. module.name
            .. " did not start. Use /auro reset " .. module.name .. " to restore its defaults."
    end
    return data
end

function engine:ResetModule(name)
    local module = self.modules[name]
    if not self.ace then return nil, "AuroUI settings are not available." end
    if not module or not module.store then return nil, "No settings to reset for " .. tostring(name) .. "." end
    if InCombatLockdown() then return nil, "Reset settings after combat." end
    module.store:ResetProfile()
    if module.status == "ready" then
        self:ApplyModuleProfile(module)
    elseif module.status == "failed" and module.problem then
        module.status, module.problem = "pending", nil
        self:RunPendingModules()
    end
    self:RefreshOptions()
    return true
end

function engine:GetDatabaseStatus()
    if not self.ace then
        return { "Settings are not available: " .. tostring(self.dbError or "AuroUI has not started yet.") }
    end
    local lines = {
        "Saved data: AuroEngineDB, " .. BASELINE .. " format " .. SCHEMA .. ".",
        "Profile: " .. self.profileName .. " (character " .. self.characterKey .. ").",
    }
    if self.priorSessions > 0 then
        lines[#lines + 1] = "Sessions saved so far: " .. self.priorSessions .. ". Settings are being kept."
    else
        lines[#lines + 1] = "First recorded session. If this message repeats after /reload,"
            .. " the game is not saving AuroUI's settings."
    end
    if self.pendingProfile then
        lines[#lines + 1] = "Reload to switch to profile " .. self.pendingProfile .. "."
    end
    return lines
end

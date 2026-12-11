local _, engine = ...

local function validName(name)
    return type(name) == "string" and name ~= "" and #name <= 64
        and not name:find("[%c|]") and name:match("^%s*(.-)%s*$") == name
end

local function copy(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local result = {}
    seen[value] = result
    for key, child in pairs(value) do result[key] = copy(child, seen) end
    return result
end

local function validateDefaults(saved, defaults, path)
    for key, value in pairs(defaults) do
        local existing = saved[key]
        if existing ~= nil then
            local label = path .. "." .. tostring(key)
            if type(existing) ~= type(value) then
                error("AuroEngine: invalid setting type at " .. label .. "; saved data was not changed.", 3)
            end
            if type(value) == "table" then validateDefaults(existing, value, label) end
        end
    end
end

local function applyDefaults(saved, defaults)
    for key, value in pairs(defaults) do
        if saved[key] == nil then
            saved[key] = copy(value)
        elseif type(value) == "table" then
            applyDefaults(saved[key], value)
        end
    end
end

function engine:InitializeDatabase()
    local character = GetUnitName and GetUnitName("player", true)
    if (issecretvalue and issecretvalue(character)) or type(character) ~= "string" or character == "" then
        error("AuroEngine: the player's full name is unavailable; saved data was not changed.")
    end
    local db = AuroEngineDB
    if db == nil then db = { schema = 2 } end
    if type(db) ~= "table" or (db.schema ~= 1 and db.schema ~= 2) then
        error("AuroEngine: unsupported or invalid saved data; it has not been changed.")
    end
    if db.profiles ~= nil and type(db.profiles) ~= "table" then
        error("AuroEngine: invalid profiles; saved data was not changed.")
    end
    local profiles = db.profiles or {}
    for profileName, profile in pairs(profiles) do
        if not validName(profileName) or type(profile) ~= "table" then
            error("AuroEngine: invalid profile entry; saved data was not changed.")
        end
    end
    local keys, pending, name
    if db.schema == 1 then
        if db.activeProfile ~= nil and (not validName(db.activeProfile) or not profiles[db.activeProfile]) then
            error("AuroEngine: active profile is missing or invalid; saved data was not changed.")
        end
        if db.pendingProfile ~= nil and (not validName(db.pendingProfile) or not profiles[db.pendingProfile]) then
            error("AuroEngine: pending profile is missing or invalid; saved data was not changed.")
        end
        keys, pending = {}, {}
        name = db.pendingProfile or db.activeProfile or "Default"
    else
        if (db.profileKeys ~= nil and type(db.profileKeys) ~= "table")
            or (db.pendingProfiles ~= nil and type(db.pendingProfiles) ~= "table") then
            error("AuroEngine: invalid profile assignments; saved data was not changed.")
        end
        keys, pending = db.profileKeys or {}, db.pendingProfiles or {}
        for key, profile in pairs(keys) do
            if type(key) ~= "string" or key == "" or not validName(profile) or not profiles[profile] then
                error("AuroEngine: invalid profile assignment; saved data was not changed.")
            end
        end
        for key, profile in pairs(pending) do
            if type(key) ~= "string" or key == "" or not validName(profile) or not profiles[profile] then
                error("AuroEngine: invalid pending profile assignment; saved data was not changed.")
            end
        end
        name = pending[character] or keys[character] or "Default"
    end

    profiles[name] = profiles[name] or {}
    keys[character], pending[character] = name, nil
    db.schema, db.profiles, db.profileKeys, db.pendingProfiles = 2, profiles, keys, pending
    db.activeProfile, db.pendingProfile = nil, nil
    AuroEngineDB = db
    self.db = db
    self.characterKey, self.profileName = character, name
end

function engine:CreateProfile(name)
    assert(self.db, "AuroEngine: database is not initialized.")
    if not validName(name) then return nil, "Profile names must be 1-64 characters without control characters or |." end
    if self.db.profiles[name] ~= nil then return nil, "A profile with that name already exists." end
    self.db.profiles[name] = {}
    return true
end

function engine:CopyProfile(source, name)
    assert(self.db, "AuroEngine: database is not initialized.")
    if not validName(source) or type(self.db.profiles[source]) ~= "table" then
        return nil, "Source profile not found or invalid."
    end
    if not validName(name) then return nil, "Profile names must be 1-64 characters without control characters or |." end
    if self.db.profiles[name] ~= nil then return nil, "A profile with that name already exists." end
    self.db.profiles[name] = copy(self.db.profiles[source])
    return true
end

function engine:CanDeleteProfile(name)
    assert(self.db, "AuroEngine: database is not initialized.")
    if not validName(name) or type(self.db.profiles[name]) ~= "table" then
        return nil, "Profile not found or invalid."
    end
    if name == "Default" then return nil, "The Default profile cannot be deleted." end
    if name == self.profileName then return nil, "The active profile cannot be deleted." end
    for _, assigned in pairs(self.db.profileKeys) do
        if assigned == name then return nil, "A character is using this profile." end
    end
    for _, pending in pairs(self.db.pendingProfiles) do
        if pending == name then return nil, "A character has a pending switch to this profile." end
    end
    return true
end

function engine:DeleteProfile(name)
    local allowed, failure = self:CanDeleteProfile(name)
    if not allowed then return nil, failure end
    self.db.profiles[name] = nil
    return true
end

function engine:QueueProfile(name)
    assert(self.db, "AuroEngine: database is not initialized.")
    if not validName(name) then return nil, "Invalid profile name." end
    if type(self.db.profiles[name]) ~= "table" then return nil, "Profile not found or invalid." end
    self.db.pendingProfiles[self.characterKey] = name ~= self.profileName and name or nil
    return true
end

function engine:GetPendingProfile()
    assert(self.db, "AuroEngine: database is not initialized.")
    return self.db.pendingProfiles[self.characterKey]
end

function engine:GetModuleDB(name, defaults)
    assert(self.db, "AuroEngine: database is not initialized.")
    assert(type(name) == "string" and name ~= "", "AuroEngine: a module name is required.")
    assert(defaults == nil or type(defaults) == "table", "AuroEngine: module defaults must be a table.")
    local profile = self.db.profiles[self.profileName]
    local data = profile[name]
    if data ~= nil and type(data) ~= "table" then
        error("AuroEngine: invalid saved data for " .. name .. "; it has not been changed.")
    end
    data = data or {}
    defaults = defaults or {}
    validateDefaults(data, defaults, name)
    applyDefaults(data, defaults)
    profile[name] = data
    return data
end

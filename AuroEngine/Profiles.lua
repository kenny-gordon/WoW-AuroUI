-- Profile operations, live profile switching and dual-spec profiles.
-- New characters use the shared "Default" profile. Every change applies live:
-- modules re-read their settings in onProfile(db). A ready module without
-- onProfile makes switches wait for /reload instead.
local _, engine = ...
local DEFAULT = engine.DEFAULT_PROFILE

local function validName(name)
    return type(name) == "string" and name ~= "" and #name <= 50
        and not name:find("[%c|]") and name:match("^%s*(.-)%s*$") == name
end
local NAME_RULE = "Profile names are 1-50 characters, without | or extra spaces."

local function blocked()
    if not engine.ace then return "AuroUI settings are not available." end
    if InCombatLockdown() then return "Change profiles after combat." end
end

local function dualSpec()
    return engine.ace.char.dualSpec
end

function engine:GetProfiles()
    local names, seen = {}, {}
    local function add(name)
        if type(name) == "string" and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    for name in pairs(self.ace.global.profiles) do add(name) end
    for _, name in ipairs(self.ace:GetProfiles()) do add(name) end
    add(self.profileName)
    table.sort(names)
    return names
end

function engine:ProfileExists(name)
    if not validName(name) then return false end
    for _, existing in ipairs(self:GetProfiles()) do
        if existing == name then return true end
    end
    return false
end

-- Re-applies one ready module after its profile data changed.
function engine:ApplyModuleProfile(module)
    local data, problem = self:PrepareModuleData(module)
    if not data then
        print("AuroUI: " .. problem)
        return
    end
    -- onProfile is optional: a module without one reads its data when it next needs it.
    if not module.options.onProfile then return end
    local ok, failure = xpcall(function() module.options.onProfile(data, module.store) end,
        function(err) return err end)
    if not ok then
        self:ReportError(module.name, "module.profile", "AuroEngine: " .. module.name
            .. " could not apply its profile: " .. tostring(failure))
    end
end

function engine:ApplyProfile()
    self.settings, self.charSettings = self.ace.profile, self.ace.char
    self.Skin:Apply()
    local retry = false
    for _, module in ipairs(self:GetModules()) do
        if module.status == "ready" then
            self:ApplyModuleProfile(module)
            self:ReconcileModule(module)
        elseif module.status == "failed" and module.problem then
            module.status, module.problem, retry = "pending", nil, true
        end
    end
    if retry then self:RunPendingModules() end
    self.Layout:Refresh()
    self:Fire("ProfileChanged", self.profileName)
    self:RefreshOptions()
end

local function liveBlockers()
    local names = {}
    for _, module in ipairs(engine:GetModules()) do
        if module.status == "ready" and not module.options.onProfile then names[#names + 1] = module.name end
    end
    return names
end

-- Switches the active profile. Returns true, or true and "reload" when a module
-- cannot switch live and the change waits for /reload.
local function switch(name)
    if name == engine.profileName then
        engine.pendingProfile = nil
        engine.db.profileKeys[engine.characterKey] = name
        return true
    end
    engine.ace.global.profiles[name] = true
    local waiting = liveBlockers()
    if #waiting > 0 then
        engine.db.profileKeys[engine.characterKey] = name
        engine.pendingProfile = name
        print("AuroUI: type /reload to use profile " .. name .. "; " .. table.concat(waiting, ", ")
            .. " cannot switch while running.")
        return true, "reload"
    end
    engine.ace:SetProfile(name)
    engine.profileName, engine.pendingProfile = name, nil
    engine:ApplyProfile()
    return true
end

function engine:SetProfile(name)
    local reason = blocked()
    if reason then return nil, reason end
    if not self:ProfileExists(name) then return nil, "Profile not found: " .. tostring(name) .. "." end
    local settings = dualSpec()
    if settings.enabled then
        local key = self.Spec:Active()
        if key then settings.profiles[key] = name end
    end
    return switch(name)
end

function engine:CreateProfile(name, copyCurrent)
    local reason = blocked()
    if reason then return nil, reason end
    if not validName(name) then return nil, NAME_RULE end
    if self:ProfileExists(name) then return nil, "A profile with that name already exists." end
    local source = self.profileName
    if copyCurrent and #liveBlockers() > 0 then
        return nil, "Copying needs every module to switch profiles live; type /reload first."
    end
    self.ace.global.profiles[name] = true
    local ok, state = self:SetProfile(name)
    if ok and copyCurrent and state ~= "reload" then
        self.ace:CopyProfile(source)
        self:ApplyProfile()
    end
    return ok, state
end

-- Copies another profile's settings into the active profile.
function engine:CopyProfile(source)
    local reason = blocked()
    if reason then return nil, reason end
    if not self:ProfileExists(source) then return nil, "Profile not found: " .. tostring(source) .. "." end
    if source == self.profileName then return nil, "Choose a different profile to copy from." end
    self.ace:CopyProfile(source, true)
    self:ApplyProfile()
    return true
end

function engine:ResetProfile()
    local reason = blocked()
    if reason then return nil, reason end
    self.ace:ResetProfile()
    self:ApplyProfile()
    return true
end

function engine:UseCharacterProfile()
    if self:ProfileExists(self.characterKey) then return self:SetProfile(self.characterKey) end
    return self:CreateProfile(self.characterKey, true)
end

function engine:UseSharedProfile()
    return self:SetProfile(DEFAULT)
end

-- Characters and dual-spec entries that point at a profile.
function engine:GetProfileReferences(name)
    local references = {}
    for character, profile in pairs(self.db.profileKeys or {}) do
        if profile == name and character ~= self.characterKey then
            references[#references + 1] = character
        end
    end
    for character, data in pairs(self.db.char or {}) do
        local settings = type(data) == "table" and data.dualSpec
        if type(settings) == "table" then
            if settings.shared == name then references[#references + 1] = character .. " (before dual spec)" end
            for key, profile in pairs(type(settings.profiles) == "table" and settings.profiles or {}) do
                if profile == name then references[#references + 1] = character .. " (" .. key .. ")" end
            end
        end
    end
    table.sort(references)
    return references
end

function engine:CanDeleteProfile(name)
    if not self.ace then return nil, "AuroUI settings are not available." end
    if not self:ProfileExists(name) then return nil, "Profile not found: " .. tostring(name) .. "." end
    if name == DEFAULT then return nil, "The Default profile cannot be deleted." end
    if name == self.profileName then return nil, "Switch to another profile before deleting this one." end
    return true, self:GetProfileReferences(name)
end

-- Deletes a profile. Characters and dual-spec entries using it move to
-- replacement (Default unless given).
function engine:DeleteProfile(name, replacement)
    local reason = blocked()
    if reason then return nil, reason end
    local allowed, failure = self:CanDeleteProfile(name)
    if not allowed then return nil, failure end
    replacement = replacement or DEFAULT
    if replacement == name or not self:ProfileExists(replacement) then
        return nil, "Choose an existing replacement profile."
    end
    for character, profile in pairs(self.db.profileKeys or {}) do
        if profile == name then self.db.profileKeys[character] = replacement end
    end
    for _, data in pairs(self.db.char or {}) do
        local settings = type(data) == "table" and data.dualSpec
        if type(settings) == "table" then
            if settings.shared == name then settings.shared = replacement end
            for key, profile in pairs(type(settings.profiles) == "table" and settings.profiles or {}) do
                if profile == name then settings.profiles[key] = replacement end
            end
        end
    end
    self.ace:DeleteProfile(name, true)
    self.ace.global.profiles[name] = nil
    self:RefreshOptions()
    return true
end

-- Dual spec ------------------------------------------------------------------

function engine:GetDualSpec()
    return dualSpec()
end

-- Selects the profile for the active talent group. initial is the login pass,
-- before modules start, so nothing needs re-applying.
function engine:SyncDualSpec(initial)
    if not self.ace then return false end
    local settings = dualSpec()
    if not settings.enabled then return false end
    local key, label = self.Spec:Active()
    if not key then return false end
    local target = settings.profiles[key] or settings.shared
    if not target or not self:ProfileExists(target) then
        if self.dualSpecMissing ~= tostring(target) then
            self.dualSpecMissing = tostring(target)
            print("AuroUI: the profile for " .. label .. " (" .. tostring(target)
                .. ") no longer exists. The current profile stays active; choose another on the Profiles page.")
        end
        return false
    end
    self.dualSpecMissing = nil
    if target == self.profileName then return true end
    if initial then
        self.ace:SetProfile(target)
        self.profileName = target
        self.settings, self.charSettings = self.ace.profile, self.ace.char
        return true
    end
    if InCombatLockdown() then
        self:WhenSafe("AuroEngine:dualSpec", function() self:SyncDualSpec() end)
        return false
    end
    local ok, state = switch(target)
    if ok and state ~= "reload" then print("AuroUI: " .. label .. " is using profile " .. target .. ".") end
    return ok
end

function engine:SetDualSpecEnabled(enabled)
    local reason = blocked()
    if reason then return nil, reason end
    local settings = dualSpec()
    if enabled then
        if settings.enabled then return true end
        local key = self.Spec:Active()
        if not key then return nil, "Talent data has not loaded yet. Try again in a moment." end
        settings.enabled, settings.shared = true, self.profileName
        settings.profiles[key] = settings.profiles[key] or self.profileName
        self:SyncDualSpec()
        return true
    end
    if not settings.enabled then return true end
    local shared = settings.shared
    settings.enabled, settings.shared = false, nil
    if shared and self:ProfileExists(shared) then return switch(shared) end
    return true
end

function engine:SetSpecProfile(key, name)
    local reason = blocked()
    if reason then return nil, reason end
    local known = false
    for _, choice in ipairs(self.Spec:Choices()) do
        if choice.value == key then known = true; break end
    end
    if not known then return nil, "Choose one of this character's talent groups." end
    if not self:ProfileExists(name) then return nil, "Profile not found: " .. tostring(name) .. "." end
    dualSpec().profiles[key] = name
    if dualSpec().enabled then self:SyncDualSpec() end
    return true
end

-- Profiles settings page -------------------------------------------------------

local function report(ok, failure)
    if not ok and failure then print("AuroUI: " .. failure) end
end

local function profileChoices()
    local choices = {}
    for _, name in ipairs(engine:GetProfiles()) do
        local label = name
        if name == DEFAULT then label = name .. " (shared)" end
        if name == engine.characterKey then label = name .. " (this character)" end
        choices[#choices + 1] = { value = name, label = label }
    end
    return choices
end

-- The profile the Delete button removes; kept while the window is open.
local toDelete

local function deletableChoices()
    local choices = {}
    for _, choice in ipairs(profileChoices()) do
        if engine:CanDeleteProfile(choice.value) then choices[#choices + 1] = choice end
    end
    return choices
end

function engine:BuildProfileSettings()
    if toDelete and not (self:ProfileExists(toDelete) and self:CanDeleteProfile(toDelete)) then toDelete = nil end
    local settings = {
        { type = "header", label = "Profile" },
        { type = "select", label = "Active profile",
          description = "Settings this character uses. Switching applies immediately.",
          choices = profileChoices,
          get = function() return engine.profileName end,
          set = function(value) report(engine:SetProfile(value)) end },
        { type = "text", label = "New profile", maxLetters = 50,
          description = "Type a name and press Enter: a new profile with default settings, used from now on.",
          get = function() return "" end,
          set = function(name) report(engine:CreateProfile(name)) end },
        { type = "text", label = "Copy this profile as", maxLetters = 50,
          description = "Type a name and press Enter: a new profile with the current settings, used from now on.",
          get = function() return "" end,
          set = function(name) report(engine:CreateProfile(name, true)) end },
    }
    local deletable = deletableChoices()
    if #deletable > 0 then
        settings[#settings + 1] = { type = "select", label = "Profile to delete", choices = deletable,
            description = "The active profile and the shared Default cannot be deleted.",
            get = function() return toDelete end,
            set = function(value) toDelete = value end }
        settings[#settings + 1] = { type = "button", label = "Delete the chosen profile",
            disabled = function() return toDelete == nil end, disabledReason = "Choose a profile to delete first.",
            action = function()
                if toDelete then report(engine:RequestDeleteProfile(toDelete)) end
            end }
    end
    if self.profileName ~= self.characterKey then
        settings[#settings + 1] = { type = "button", label = "Use a profile just for this character",
            description = "Copies the current settings into a profile named after this character and switches to it.",
            action = function() report(engine:UseCharacterProfile()) end }
    end
    if self.profileName ~= DEFAULT then
        settings[#settings + 1] = { type = "button", label = "Use the shared Default profile",
            description = "Switches back to the profile new characters use.",
            action = function() report(engine:UseSharedProfile()) end }
    end
    settings[#settings + 1] = { type = "button", label = "Reset this profile", confirm = true,
        description = "Returns every AuroUI setting in the active profile to its default. Other profiles are unchanged.",
        action = function() report(engine:ResetProfile()) end }
    settings[#settings + 1] = { type = "header", label = "Share" }
    settings[#settings + 1] = { type = "button", label = "Export this profile",
        description = "Shows the active profile as one line of text to copy into chat, a forum or Discord.",
        action = function() engine:ShowProfileExport() end }
    settings[#settings + 1] = { type = "button", label = "Import a profile string",
        description = "Paste a profile string from another character or player. It is added as a new profile; "
            .. "nothing existing is changed.",
        action = function() engine:ShowProfileImport() end }
    settings[#settings + 1] = { type = "header", label = "Dual spec" }
    settings[#settings + 1] = { type = "toggle", label = "Switch profile with talent group",
        description = "Each talent group can use its own profile. AuroUI switches when you change spec;"
            .. " in combat it waits until combat ends.",
        get = function() return dualSpec().enabled end,
        set = function(value) report(engine:SetDualSpecEnabled(value)) end }
    if dualSpec().enabled then
        for _, choice in ipairs(self.Spec:Choices()) do
            local key = choice.value
            settings[#settings + 1] = { type = "select", label = choice.label .. " profile",
                description = "The profile used while " .. choice.label .. " is active.",
                choices = profileChoices,
                get = function() return dualSpec().profiles[key] or dualSpec().shared or engine.profileName end,
                set = function(value) report(engine:SetSpecProfile(key, value)) end }
        end
    end
    return settings
end

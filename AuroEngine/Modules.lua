local _, engine = ...

engine.modules = {}
local order = {}
local commands = {}
local shortcuts = {}
local reserved = { allow = true, blizzard = true, bug = true, controls = true, cpu = true, db = true, debug = true, disable = true, enable = true, export = true, grid = true,
    help = true, import = true, layout = true, lock = true, logs = true, minimap = true, modules = true, options = true,
    positions = true, probe = true, profile = true, report = true, reset = true, unlock = true, version = true, welcome = true }
local reservedNames = { AuroEngine = true, Overview = true, Profiles = true, Layout = true, Appearance = true }
-- Sidebar groups, in order. Engine pages sit under Setup.
engine.categories = { "Frames", "Combat", "Interface", "Tools" }
local categorySet = {}
for _, category in ipairs(engine.categories) do categorySet[category] = true end
local running = false

function engine:RegisterModule(name, options)
    assert(type(name) == "string" and name ~= "", "AuroEngine: a module name is required.")
    assert(not reservedNames[name], "AuroEngine: the module name is reserved: " .. name)
    assert(type(options) == "table" and type(options.setup) == "function",
        "AuroEngine: module setup must be a function.")
    assert(not self.modules[name], "AuroEngine: module already registered: " .. name)
    for _, key in ipairs({ "defaults", "charDefaults", "globalDefaults" }) do
        assert(options[key] == nil or type(options[key]) == "table", "AuroEngine: module " .. key .. " must be a table.")
    end
    assert(options.version == nil or (type(options.version) == "number" and options.version >= 1
        and options.version % 1 == 0), "AuroEngine: module version must be a positive integer.")
    assert(options.migrate == nil or type(options.migrate) == "function",
        "AuroEngine: module migrate must be a function.")
    -- selfTest(add): optional checks for /auro report; add(level, text) with
    -- level "pass", "warn" or "fail". Runs protected while the module is on.
    for _, key in ipairs({ "onProfile", "onEnable", "onDisable", "selfTest" }) do
        assert(options[key] == nil or type(options[key]) == "function", "AuroEngine: module " .. key
            .. " must be a function.")
    end
    for _, key in ipairs({ "enabledByDefault", "reloadToDisable", "appearance" }) do
        assert(options[key] == nil or type(options[key]) == "boolean", "AuroEngine: module " .. key
            .. " must be a boolean.")
    end
    assert(options.category == nil or categorySet[options.category],
        "AuroEngine: module category must be Frames, Combat, Interface or Tools.")
    assert(options.description == nil or type(options.description) == "string",
        "AuroEngine: module descriptions must be text.")
    -- title: the name players see in the settings window and messages; the
    -- module name stays the key for saved settings, commands and logs.
    assert(options.title == nil or (type(options.title) == "string" and options.title ~= ""),
        "AuroEngine: module title must be text.")
    -- about: the longer text under the page title; description stays one line (the overview).
    assert(options.about == nil or type(options.about) == "string", "AuroEngine: module about must be text.")
    assert(options.secure == nil or type(options.secure) == "boolean",
        "AuroEngine: module secure must be a boolean.")
    assert(options.minApi == nil or (type(options.minApi) == "number" and options.minApi >= 1
        and options.minApi % 1 == 0), "AuroEngine: module minimum API must be a positive integer.")
    assert(options.provides == nil or type(options.provides) == "table",
        "AuroEngine: module provides must be a table of capability weights.")
    for capability, weight in pairs(options.provides or {}) do
        assert(type(capability) == "string" and capability:match("^%a[%w_]*$") and type(weight) == "number"
            and weight > 0, "AuroEngine: each provided capability needs a name and a positive weight.")
    end
    assert(options.conflicts == nil or type(options.conflicts) == "table",
        "AuroEngine: module conflicts must be a list.")
    assert(options.controls == nil or type(options.controls) == "table",
        "AuroEngine: module controls must be a list.")
    assert(not options.controls or #options.controls <= 2,
        "AuroEngine: a module may have at most two controls.")
    -- controls: the module's quick actions, at the top of its page: label and
    -- action functions, and an optional description (text or a function)
    -- for the button's tooltip. opens() gives a secure button to click for the
    -- player in place of action, opened() runs after it (Opener.lua).
    for _, control in ipairs(options.controls or {}) do
        assert(type(control) == "table" and type(control.label) == "function"
            and type(control.action) == "function",
            "AuroEngine: module controls require label and action functions.")
        local description = control.description
        assert(description == nil or type(description) == "string" or type(description) == "function",
            "AuroEngine: a control's description must be text or a function.")
    end
    assert(options.settings == nil or type(options.settings) == "table",
        "AuroEngine: module settings must be a list.")
    -- readability = { compact = { [key] = value }, comfortable = { ... }, summary = { ... } }:
    -- the module's sizes for the readability presets (Readability.lua).
    assert(options.readability == nil or (type(options.readability) == "table"
        and type(options.readability.compact) == "table" and type(options.readability.comfortable) == "table"),
        "AuroEngine: module readability needs compact and comfortable tables.")
    -- appearance = true: the module's page ends with an Appearance section
    -- (suite or custom look) and its regions can use a custom appearance.
    if options.appearance then
        local merged = {}
        for _, setting in ipairs(options.settings or {}) do merged[#merged + 1] = setting end
        for _, setting in ipairs(self:BuildModuleAppearanceSettings(name)) do merged[#merged + 1] = setting end
        options.settings = merged
    end
    -- Every module with saved settings ends its page with a Reset section.
    if options.defaults then
        local merged = {}
        for _, setting in ipairs(options.settings or {}) do merged[#merged + 1] = setting end
        for _, setting in ipairs(self:BuildModuleResetSettings(name, options.title)) do merged[#merged + 1] = setting end
        options.settings = merged
    end
    self:ValidateSettings(options.settings or {})
    for _, conflict in ipairs(options.conflicts or {}) do
        assert(type(conflict) == "string" and conflict ~= "", "AuroEngine: invalid conflict name.")
    end
    if options.command ~= nil then
        assert(type(options.command) == "string" and options.command:match("^[a-z][a-z0-9_]*$"),
            "AuroEngine: module command must be a lowercase identifier.")
        assert(not reserved[options.command] and not commands[options.command],
            "AuroEngine: module command is already in use: " .. options.command)
        assert(type(options.onCommand) == "function", "AuroEngine: module command handler is required.")
    else
        assert(options.onCommand == nil, "AuroEngine: module command name is required.")
    end
    -- ENG-11: a module with a command also answers /a<command> unless it
    -- names its own shortcut or turns it off with shortcut = false.
    local shortcut = options.shortcut
    if shortcut == nil and options.command then shortcut = "a" .. options.command end
    if shortcut ~= nil and shortcut ~= false then
        assert(options.command and type(shortcut) == "string" and shortcut:match("^[a-z][a-z0-9_]*$"),
            "AuroEngine: module shortcut must be a lowercase identifier on a module with a command.")
        assert(shortcut ~= "auro" and not shortcuts[shortcut],
            "AuroEngine: module shortcut is already in use: " .. shortcut)
    else
        shortcut = nil
    end
    local module = setmetatable({ name = name, options = options, status = "pending", shortcut = shortcut },
        { __index = self.ModuleHandle })
    self:BindSettings(module)
    if options.minApi and options.minApi > self.apiVersion then
        module.status = "incompatible"
        print("AuroUI: " .. name .. " requires AuroEngine API " .. options.minApi
            .. "; installed API is " .. self.apiVersion .. ".")
    end
    self.modules[name] = module
    order[#order + 1] = module
    if options.command then commands[options.command] = module end
    if shortcut then shortcuts[shortcut] = module end
    if self.loggedIn then
        self:RegisterShortcuts()
        self:RunPendingModules()
    end
    return module
end

function engine:GetModuleByCommand(command)
    return commands[command]
end

-- ENG-11: registers each module's shortcut once, at login (when the other
-- addons have registered theirs) or when the module arrives later. A slash
-- command the client already knows stays with its owner; the module's
-- shortcutSlash is then nil and /auro <command> still works.
local registeredShortcuts = {}
local function knownSlashes()
    local known = {}
    for key, value in pairs(_G) do
        if type(key) == "string" and key:find("^SLASH_") and type(value) == "string" then
            known[value:lower()] = true
        end
    end
    return known
end

-- Registers slash commands for a module's own handler, skipping any the
-- client already knows (another addon's stays with it). key names the
-- SlashCmdList entry; returns the commands taken, in order.
function engine:RegisterSlash(key, slashes, handler)
    assert(type(key) == "string" and key:match("^[%w_]+$"), "AuroEngine: slash keys must be identifiers.")
    assert(type(slashes) == "table" and type(handler) == "function", "AuroEngine: slashes need a list and a handler.")
    assert(SlashCmdList["AUROUI_" .. key:upper()] == nil, "AuroEngine: slash key already registered: " .. key)
    local known, taken = knownSlashes(), {}
    for _, slash in ipairs(slashes) do
        slash = slash:lower()
        if not known[slash] then
            taken[#taken + 1] = slash
            _G["SLASH_AUROUI_" .. key:upper() .. #taken] = slash
        end
    end
    if #taken > 0 then
        SlashCmdList["AUROUI_" .. key:upper()] = function(message)
            handler((message or ""):match("^%s*(.-)%s*$"))
        end
    end
    return taken
end

function engine:RegisterShortcuts()
    local known
    for _, module in ipairs(order) do
        if module.shortcut and not registeredShortcuts[module] then
            registeredShortcuts[module] = true
            known = known or knownSlashes()
            local slash = "/" .. module.shortcut
            if not known[slash] then
                local key = "AUROUI_" .. module.shortcut:upper()
                _G["SLASH_" .. key .. "1"] = slash
                SlashCmdList[key] = function(message)
                    self:RunModuleCommand(module, (message or ""):match("^%s*(.-)%s*$"))
                end
                module.shortcutSlash = slash
            end
        end
    end
end

-- The name players see: the module's title, else its name. Settings pages
-- and unknown names give themselves back.
function engine:ModuleTitle(name)
    local module = self.modules[name]
    return module and module.options.title or name
end

-- A module typed by name, title or command (any case), or nil.
function engine:FindModule(text)
    local wanted = tostring(text or ""):lower():match("^%s*(.-)%s*$")
    if wanted == "" then return nil end
    for _, module in ipairs(order) do
        local options = module.options
        if module.name:lower() == wanted or (options.title and options.title:lower() == wanted)
            or (options.command and options.command == wanted) then
            return module.name
        end
    end
end

function engine:OnLogin()
    if self.loggedIn or self.startFailed then return end
    self.events:UnregisterEvent("PLAYER_LOGIN")
    local ok, failure = self:InitializeDatabase()
    if not ok then
        self.startFailed = true
        print("AuroUI: " .. failure .. " Type /auro db for details.")
        return
    end
    self:SyncDualSpec(true)
    self.Spec:Refresh()
    self.Skin:Apply()
    if self.BlizzardFonts then self.BlizzardFonts:Apply() end
    if self.Boxes then self.Boxes:Init() end
    self.Launcher:Register()
    self.loggedIn = true
    self:RegisterShortcuts()
    self:RunPendingModules()
    self:CheckVersions()
    self:StartVersionNotice()
    if self.Welcome then self.Welcome:ShowIfNew() end
end

-- The Reset section at the end of a module's page: its frame positions (when
-- it has movable frames) and all its settings in the active profile. Both
-- apply at once; account-wide data (such as AuroAlts' characters) is kept.
function engine:BuildModuleResetSettings(name, title)
    title = title or name
    local function report(ok, failure, success)
        if engine.SetOptionsStatus then engine:SetOptionsStatus(ok and success or failure) end
        if not ok then print("AuroUI: " .. tostring(failure)) end
    end
    local function hasFrames()
        for _, owner in ipairs(engine.Layout and engine.Layout:GetOwners() or {}) do
            if owner == name then return true end
        end
        return false
    end
    return {
        { type = "header", label = "Reset" },
        { type = "note", label = "Reset guidance", text = function()
            return "Use the smallest reset that fixes the problem. These change only " .. title
                .. " in the profile '" .. tostring(engine.profileName) .. "'; other modules and profiles "
                .. "are unchanged. Appearance > Reset custom appearance resets only its look."
        end },
        { type = "button", label = "Reset positions", confirm = true, whenOff = true,
          description = "Return " .. title .. "'s frames to their default positions. Sizes and other settings "
              .. "are unchanged.",
          hidden = function() return not hasFrames() end,
          action = function()
              local ok, failure = engine.Layout:Reset(name)
              report(ok, failure, title .. " frames returned to their default positions.")
          end },
        { type = "button", label = "Reset all settings", confirm = true, whenOff = true,
          description = "Restore every " .. title .. " setting in this profile to its default. Applies at once.",
          action = function()
              local ok, failure = engine:ResetModule(name)
              report(ok, failure, title .. " settings restored to defaults.")
          end },
    }
end

local function conflictingAddon(module, settings)
    if not module.options.conflicts or #module.options.conflicts == 0 then return end
    local allowed = settings.allowConflicts[module.name]
    assert(allowed == nil or type(allowed) == "boolean", "Invalid conflict preference for " .. module.name)
    if allowed then return end
    local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded
    assert(type(isLoaded) == "function", "Cannot check addon conflicts on this client.")
    for _, addon in ipairs(module.options.conflicts) do
        if isLoaded(addon) then return addon end
    end
end

function engine:RunPendingModules()
    if running or not self.loggedIn then return end
    running, self.startingModules = true, true
    local failures = {}
    local index = 1
    while index <= #order do
        local module = order[index]
        if module.status == "pending" then
            local ok, failure = xpcall(function()
                local conflict = conflictingAddon(module, self.charSettings)
                if conflict then
                    module.status, module.conflict = "paused", conflict
                    print("AuroUI: " .. self:ModuleTitle(module.name) .. " paused because " .. conflict
                        .. " is loaded. Use /auro allow " .. (module.options.command or module.name)
                        .. " to run it anyway.")
                    self:Fire("ModulePaused", module.name, conflict)
                    return
                end
                if module.options.secure and InCombatLockdown() then return end
                module.status = "starting"
                local db, problem = self:PrepareModuleData(module)
                if not db then
                    module.status, module.problem = "failed", problem
                    print("AuroUI: " .. problem)
                    return
                end
                module.options.setup(db, module.store)
                module.status = "ready"
            end, function(err) return err end)
            if not ok then
                module.status = "failed"
                self:ReleaseModule(module)
                failures[#failures + 1] = { module = module, message = "AuroEngine: " .. module.name
                    .. " setup failed: " .. tostring(failure) }
            elseif module.status == "ready" then
                self:Fire("ModuleReady", module.name)
                self:ReconcileModule(module)
                self.Log:Started(module.name, module.active == true)
            elseif module.status == "failed" then
                self.Log:Warn(module.name, "module.data", module.problem)
                self:Fire("ModuleFailed", module.name, module.problem)
            end
        end
        index = index + 1
    end
    running, self.startingModules = false, nil

    self:UpdateCombatEvent()
    self:RefreshOptions()
    for _, failure in ipairs(failures) do
        self:ReportError(failure.module.name, "module.setup", failure.message)
        self:Fire("ModuleFailed", failure.module.name, failure.message)
    end
end

-- Lifecycle ---------------------------------------------------------------------
-- Each module's on/off state is saved per profile. setup runs once; onEnable
-- and onDisable run on every change. Turning a module off removes everything
-- it registered through its handle. A module without onDisable (or with
-- reloadToDisable) turns off after /reload.

function engine:IsModuleEnabled(name)
    local module = self.modules[name]
    if not module then return false end
    local saved = self.settings and self.settings.modules[name]
    if type(saved) == "boolean" then return saved end
    return module.options.enabledByDefault ~= false
end

local function activate(module)
    module.active = true
    local options = module.options
    if options.onEnable then
        local ok = engine:Protect(module.name, "module.enable", options.onEnable, module.store.profile, module.store)
        if not ok then
            engine:ReleaseModule(module)
            module.active = false
            engine:Fire("ModuleFailed", module.name, "could not turn on")
            return nil, engine:ModuleTitle(module.name) .. " could not turn on; see /auro logs."
        end
    end
    -- At login one entry names every module (Log:Started).
    if not engine.startingModules then engine.Log:Action(module.name, "module.enable", "Turned on.") end
    engine:Fire("ModuleEnabled", module.name)
    return true
end

local function deactivate(module)
    local options = module.options
    if options.reloadToDisable or not options.onDisable then
        if not module.reloadNeeded then
            module.reloadNeeded = true
            print("AuroUI: " .. engine:ModuleTitle(module.name) .. " turns off after /reload.")
        end
        return true, "reload"
    end
    engine:Protect(module.name, "module.disable", options.onDisable, module.store.profile, module.store)
    engine:ReleaseModule(module)
    module.active = false
    engine.Log:Action(module.name, "module.disable", "Turned off.")
    engine:Fire("ModuleDisabled", module.name)
    return true
end

-- Brings a ready module in line with its saved on/off state.
function engine:ReconcileModule(module)
    if module.status ~= "ready" then return true end
    local wanted = self:IsModuleEnabled(module.name)
    if wanted == (module.active == true) then
        if wanted then module.reloadNeeded = nil end
        return true
    end
    if module.options.secure and InCombatLockdown() then
        self:WhenSafe("AuroEngine:module:" .. module.name, function() self:ReconcileModule(module) end)
        return true, "combat"
    end
    if wanted then return activate(module) end
    return deactivate(module)
end

function engine:SetModuleEnabled(name, enabled)
    local module = self.modules[name]
    if not self.ace then return nil, "AuroUI settings are not available." end
    if not module then return nil, "No module named " .. tostring(name) .. "." end
    self.settings.modules[name] = not not enabled
    local ok, state = self:ReconcileModule(module)
    self:RefreshOptions()
    return ok, state
end

-- Turns every module on or off at once. Returns how many changed; modules
-- that wait for combat or a reload say so in chat as usual.
function engine:SetAllModulesEnabled(enabled)
    if not self.ace then return 0 end
    local changed = 0
    for _, module in ipairs(order) do
        if self:IsModuleEnabled(module.name) ~= (enabled and true or false) then
            self.settings.modules[module.name] = enabled and true or false
            self:ReconcileModule(module)
            changed = changed + 1
        end
    end
    self:RefreshOptions()
    return changed
end

-- One sentence for the result of a module switch, for chat and the window.
function engine:ModuleSwitchMessage(name, on, ok, state)
    name = self:ModuleTitle(name)
    if not ok then return state or (name .. " could not change.") end
    if state == "combat" then return name .. (on and " turns on" or " turns off") .. " after combat." end
    if state == "reload" then return name .. " turns off after a reload." end
    return name .. (on and " is on." or " is off.")
end

function engine:AllowModule(name)
    name = self:FindModule(name) or name
    local module = self.modules[name]
    if not module or module.status ~= "paused" then return nil, "Module is not paused by a conflict." end
    self.charSettings.allowConflicts[name] = true
    module.status, module.conflict = "pending", nil
    self:RunPendingModules()
    return true
end

function engine:HasPendingModules()
    if not self.loggedIn then return false end
    for _, module in ipairs(order) do
        if module.status == "pending" then return true end
    end
    return false
end

function engine:GetModules()
    local result = {}
    for i, module in ipairs(order) do result[i] = module end
    return result
end

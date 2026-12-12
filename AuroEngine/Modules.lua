local _, engine = ...

engine.modules = {}
local order = {}
local commands = {}
local reserved = { allow = true, db = true, grid = true, help = true, layout = true, lock = true, modules = true,
    options = true, positions = true, profile = true, reset = true, unlock = true }
local reservedNames = { AuroEngine = true, Overview = true, Profiles = true, Layout = true, Appearance = true }
local running = false

function engine:ValidateSettings(settings)
    for _, setting in ipairs(settings) do
        assert(type(setting) == "table" and type(setting.label) == "string" and setting.label ~= "",
            "AuroEngine: settings require a label.")
        assert(setting.description == nil or type(setting.description) == "string",
            "AuroEngine: setting descriptions must be text.")
        if setting.type == "toggle" or setting.type == "range" then
            assert(type(setting.get) == "function" and type(setting.set) == "function",
                "AuroEngine: settings require get and set functions.")
            if setting.type == "range" then
                assert(setting.format == nil or type(setting.format) == "function",
                    "AuroEngine: range format must be a function.")
                assert(type(setting.min) == "number" and type(setting.max) == "number"
                    and type(setting.step) == "number" and setting.min < setting.max and setting.step > 0,
                    "AuroEngine: invalid setting range.")
            end
        elseif setting.type == "select" then
            assert(type(setting.get) == "function" and type(setting.set) == "function"
                and (type(setting.choices) == "table" or type(setting.choices) == "function"),
                "AuroEngine: select settings require choices, get and set.")
        elseif setting.type == "button" then
            assert(type(setting.action) == "function", "AuroEngine: setting buttons require an action.")
            assert(setting.confirm == nil or type(setting.confirm) == "boolean",
                "AuroEngine: button confirm must be a boolean.")
        else
            assert(setting.type == "header", "AuroEngine: unknown setting type.")
        end
    end
end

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
    assert(options.onProfile == nil or type(options.onProfile) == "function",
        "AuroEngine: module onProfile must be a function.")
    assert(options.description == nil or type(options.description) == "string",
        "AuroEngine: module descriptions must be text.")
    assert(options.secure == nil or type(options.secure) == "boolean",
        "AuroEngine: module secure must be a boolean.")
    assert(options.minApi == nil or (type(options.minApi) == "number" and options.minApi >= 1
        and options.minApi % 1 == 0), "AuroEngine: module minimum API must be a positive integer.")
    assert(options.conflicts == nil or type(options.conflicts) == "table",
        "AuroEngine: module conflicts must be a list.")
    assert(options.controls == nil or type(options.controls) == "table",
        "AuroEngine: module controls must be a list.")
    assert(not options.controls or #options.controls <= 3,
        "AuroEngine: a module may have at most three controls.")
    for _, control in ipairs(options.controls or {}) do
        assert(type(control) == "table" and type(control.label) == "function"
            and type(control.action) == "function",
            "AuroEngine: module controls require label and action functions.")
    end
    assert(options.settings == nil or type(options.settings) == "table",
        "AuroEngine: module settings must be a list.")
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
    local module = { name = name, options = options, status = "pending" }
    if options.minApi and options.minApi > self.apiVersion then
        module.status = "incompatible"
        print("AuroUI: " .. name .. " requires AuroEngine API " .. options.minApi
            .. "; installed API is " .. self.apiVersion .. ".")
    end
    self.modules[name] = module
    order[#order + 1] = module
    if options.command then commands[options.command] = module end
    if self.loggedIn then self:RunPendingModules() end
    return module
end

function engine:GetModuleByCommand(command)
    return commands[command]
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
    self.loggedIn = true
    self:RunPendingModules()
end

local function conflictingAddon(module, settings)
    if not module.options.conflicts or #module.options.conflicts == 0 then return end
    local allowed = settings.allowConflicts[module.name]
    assert(allowed == nil or type(allowed) == "boolean", "Invalid conflict preference for " .. module.name)
    if allowed then return end
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    assert(type(isLoaded) == "function", "Cannot check addon conflicts on this client.")
    for _, addon in ipairs(module.options.conflicts) do
        if isLoaded(addon) then return addon end
    end
end

function engine:RunPendingModules()
    if running or not self.loggedIn then return end
    running = true
    local failures = {}
    local index = 1
    while index <= #order do
        local module = order[index]
        if module.status == "pending" then
            local ok, failure = xpcall(function()
                local conflict = conflictingAddon(module, self.charSettings)
                if conflict then
                    module.status, module.conflict = "paused", conflict
                    print("AuroUI: " .. module.name .. " paused because " .. conflict
                        .. " is loaded. Use /auro allow " .. module.name .. " to run it anyway.")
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
                failures[#failures + 1] = "AuroEngine: " .. module.name .. " setup failed: " .. tostring(failure)
            end
        end
        index = index + 1
    end
    running = false

    self:UpdateCombatEvent()
    self:RefreshOptions()
    for _, failure in ipairs(failures) do geterrorhandler()(failure) end
end

function engine:AllowModule(name)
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

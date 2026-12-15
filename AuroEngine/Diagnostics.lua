local _, engine = ...

-- Bug reports: what AuroUI was doing when something failed (DescribeContext,
-- attached to each logged problem), a health check of every module
-- (CheckModules), and one text with all of it plus this session's problems
-- (BuildReport, /auro report). Nothing here runs until asked.

local Diagnostics = {}
engine.Diagnostics = Diagnostics

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok or engine.IsSecret(a) or engine.IsSecret(b) then return nil end
    return a, b
end

local function lookup(path)
    local value = _G
    for part in path:gmatch("[^%.]+") do
        if type(value) ~= "table" then return nil end
        value = value[part]
    end
    return value
end

-- One line: layout, combat, where the player is, and the modules that are on.
-- Holds no names of players, characters or profiles.
function engine:DescribeContext()
    local parts = {}
    local layout = self.Layout and call(self.Layout.GetActiveLayout, self.Layout)
    if layout then parts[#parts + 1] = "layout " .. tostring(call(self.Layout.GetLayoutLabel, self.Layout, layout) or layout) end
    parts[#parts + 1] = call(InCombatLockdown) and "in combat" or "out of combat"
    local inside, kind = call(IsInInstance)
    if inside and type(kind) == "string" then parts[#parts + 1] = "in " .. kind end
    local members = call(GetNumGroupMembers)
    if type(members) == "number" and members > 0 then
        parts[#parts + 1] = (call(IsInRaid) and "raid of " or "group of ") .. members
    end
    if self.EditMode and call(self.EditMode.IsActive, self.EditMode) then parts[#parts + 1] = "Edit Mode open" end
    if self.Layout and call(self.Layout.IsUnlocked, self.Layout) then parts[#parts + 1] = "frames unlocked" end
    local on = {}
    for _, module in ipairs(self.GetModules and self:GetModules() or {}) do
        if module.active then on[#on + 1] = module.name:gsub("^Auro", "") end
    end
    parts[#parts + 1] = "on: " .. (#on > 0 and table.concat(on, " ") or "none")
    return table.concat(parts, ", ")
end

-- The C_ APIs each addon's code names (AuroEngine/ProbeAPIs.lua) that this
-- client lacks, as { addon, api } in addon order.
function Diagnostics:MissingAPIs()
    local missing, addons = {}, {}
    for addon in pairs(engine.UsedAPIs or {}) do addons[#addons + 1] = addon end
    table.sort(addons)
    for _, addon in ipairs(addons) do
        for _, api in ipairs(engine.UsedAPIs[addon]) do
            if lookup(api) == nil then missing[#missing + 1] = { addon = addon, api = api } end
        end
    end
    return missing
end

-- Events modules asked for that this client does not have, as lines.
function Diagnostics:MissingEvents()
    local lines, modules = {}, {}
    for module in pairs(engine.missingEvents or {}) do modules[#modules + 1] = module end
    table.sort(modules)
    for _, module in ipairs(modules) do
        local events = {}
        for event in pairs(engine.missingEvents[module]) do events[#events + 1] = event end
        table.sort(events)
        lines[#lines + 1] = module .. ": " .. table.concat(events, ", ")
    end
    return lines
end

local LEVELS = { pass = "[ ok ]", warn = "[warn]", fail = "[FAIL]" }

-- The engine's own services: matching versions, the message channel and the
-- newer-version notice (ENG-105), and the readability presets (ENG-94).
function Diagnostics:CheckEngine(add)
    local name = "AuroEngine"
    if engine.GetVersions then
        local count, mismatched = 0, 0
        for _, entry in ipairs(engine:GetVersions()) do
            count = count + 1
            if not entry.matches then
                mismatched = mismatched + 1
                add("warn", name, entry.name .. " " .. entry.version .. " does not match AuroEngine " .. engine.version
                    .. "; install it from the same release.")
            end
        end
        if mismatched == 0 then
            add("pass", name, count .. " addon(s) match AuroEngine " .. tostring(engine.version) .. ".")
        end
    end
    if engine.DescribeComm then
        local comm = engine:DescribeComm()
        local types = #comm.types > 0 and table.concat(comm.types, ", ") or "none"
        if (comm.versionService or #comm.types > 0) and not comm.open then
            add("fail", name, "AuroUI's message channel did not open (" .. tostring(comm.fault or "no reason given")
                .. "); version answers and messages are off.")
        elseif not comm.answers then
            add("pass", name, "No version answers: this build has no release number (" .. tostring(engine.version)
                .. "). Message types: " .. types .. ".")
        else
            add("pass", name, "Message channel " .. (comm.open and "open" or "closed") .. ", newer-version notice "
                .. (engine:VersionNoticeOn() and "on" or "off") .. ". Message types: " .. types .. ".")
        end
    end
    if engine.Readability then
        local checked, problems = engine.Readability:Check()
        for _, problem in ipairs(problems) do add("fail", name, "Readability preset: " .. problem) end
        if #problems == 0 and checked > 0 then
            add("pass", name, "Readability presets: every size of " .. checked .. " module(s) is a valid setting.")
        end
    end
end

-- Checks every registered module: its state, its frames, and its own
-- selfTest. Returns lines and the number of warn and fail results.
function Diagnostics:CheckModules()
    local lines, warnings, failures = {}, 0, 0
    local function add(level, name, message)
        if not LEVELS[level] then level = "warn" end
        if level == "warn" then warnings = warnings + 1 elseif level == "fail" then failures = failures + 1 end
        lines[#lines + 1] = LEVELS[level] .. " " .. name .. ": " .. tostring(message)
    end
    self:CheckEngine(add)
    for _, module in ipairs(engine:GetModules()) do
        local name, title = module.name, engine:ModuleTitle(module.name)
        local enabled = engine:IsModuleEnabled(name)
        if module.status == "failed" then
            add("fail", name, title .. " failed to start: " .. tostring(module.problem or "see the log below") .. ".")
        elseif module.status == "incompatible" then
            add("fail", name, title .. " needs a newer AuroEngine (API " .. tostring(module.options.minApi) .. ").")
        elseif module.status == "paused" then
            add("warn", name, title .. " is paused because " .. tostring(module.conflict) .. " is loaded.")
        elseif module.status ~= "ready" then
            add("warn", name, title .. " has not started (" .. module.status .. ").")
        elseif enabled and not module.active then
            add("warn", name, title .. " is turned on in settings but not running.")
        elseif not enabled then
            add("pass", name, title .. " is turned off.")
        else
            local frames, problems = 0, 0
            for _, entry in ipairs(engine.Layout and engine.Layout:GetEntries(name) or {}) do
                local ok, width, height = pcall(entry.spec.size)
                if not ok or engine.IsSecret(width) or engine.IsSecret(height) then
                    problems = problems + 1
                    add("warn", name, entry.spec.label .. ": its size could not be read.")
                elseif type(width) ~= "number" or type(height) ~= "number" or width < 0 or height < 0 then
                    problems = problems + 1
                    add("warn", name, entry.spec.label .. ": it reports no size.")
                end
                frames = frames + 1
            end
            if module.options.selfTest then
                local ok = engine:Protect(name, "module.selfTest", module.options.selfTest, function(level, message)
                    if level ~= "pass" then problems = problems + 1 end
                    add(level, name, message)
                end)
                if not ok then
                    problems = problems + 1
                    add("fail", name, "its self-test failed; see the log below.")
                end
            end
            if problems == 0 then
                add("pass", name, title .. " is running" .. (frames > 0 and (", " .. frames .. " frame(s)") or "") .. ".")
            end
        end
    end
    return lines, warnings, failures
end

-- Problems of this session, newest first, with their context and trail.
local function sessionProblems()
    local Log, lines = engine.Log, {}
    for i = #Log.entries, 1, -1 do
        local entry = Log.entries[i]
        if entry.session ~= Log.session then break end
        if entry.level == "error" or entry.level == "warn" then
            local stamp = date and date("%H:%M:%S", entry.last) or tostring(entry.last)
            lines[#lines + 1] = stamp .. " [" .. entry.level .. "] " .. entry.module .. " / " .. entry.event
                .. (entry.count > 1 and (" (x" .. entry.count .. ")") or "")
            lines[#lines + 1] = entry.message
            if entry.context and entry.context ~= "" then lines[#lines + 1] = "While: " .. entry.context end
            if entry.stack ~= "" then lines[#lines + 1] = entry.stack end
            if entry.trail then lines[#lines + 1] = "Steps before it:\n" .. entry.trail end
            lines[#lines + 1] = ""
        end
    end
    return lines
end

function Diagnostics:BuildReport()
    local lines = {}
    local function add(text) lines[#lines + 1] = text end
    add("AuroUI bug report, AuroEngine " .. tostring(engine.version) .. " (API " .. tostring(engine.apiVersion) .. ")")
    if type(GetBuildInfo) == "function" then
        local version, build, _, interface = GetBuildInfo()
        add("Client " .. tostring(version) .. " build " .. tostring(build) .. ", interface " .. tostring(interface))
    end
    add("Capture: " .. tostring(engine.Log.capture or "not started") .. ", "
        .. (engine.Log.debug and "debug on" or "debug off"))
    add("Now: " .. engine:DescribeContext())
    add("Nothing is uploaded; review the text before sharing it.")
    add("")

    add("== Modules ==")
    local checks, warnings, failures = self:CheckModules()
    for _, line in ipairs(checks) do add(line) end
    add(failures .. " failure(s), " .. warnings .. " warning(s).")
    add("")

    local missing = self:MissingAPIs()
    add("== Client APIs AuroUI uses that are missing ==")
    if #missing == 0 then add("None.") end
    for _, item in ipairs(missing) do add(item.addon .. ": " .. item.api) end
    add("")

    local events = self:MissingEvents()
    add("== Events not on this client ==")
    if #events == 0 then add("None.") end
    for _, line in ipairs(events) do add(line) end
    add("")

    add("== Problems this session ==")
    local problems = sessionProblems()
    if #problems == 0 then add("None.") end
    for _, line in ipairs(problems) do add(line) end
    return table.concat(lines, "\n")
end

function Diagnostics:ShowReport()
    engine.UI.ShowShare("export", { title = "AuroUI bug report",
        note = "Ctrl+C copies it. Paste it into a bug report; it holds no character names.",
        text = self:BuildReport() })
end

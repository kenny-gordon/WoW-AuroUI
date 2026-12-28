local addonName, engine = ...

-- Self-checks and the report code.
--
-- While you play, AuroUI records what it can check on its own: each module's
-- self-test (run a little after login, after combat and when the group or
-- zone changes), whether each movable frame has a size and sits on screen,
-- the engine events that fired and the /auro commands that ran. Each result
-- is kept as a pass, warn or fail count with where it happened (solo, group,
-- raid, instance), in the saved log (AuroEngineLog.checks), so it survives
-- /reload.
--
-- /auro report code packs those results, the client build, the modules and
-- their state, this profile's settings, other loaded addons and AuroUI's
-- recent problems into one line of text, like a profile string. Pasted to a
-- developer, dev/tools/report.lua decodes it and lists which in-game checks
-- it proves. Nothing is uploaded, and it holds no character, realm or
-- profile names (a player's own /auro bug notes are kept as written).
--
-- The self-checks also leave a snapshot (AuroEngineLog.snapshot: the client,
-- modules, missing APIs, other addons), so dev/tools/report.lua --saved reads
-- the same report from the saved-variables file, with nothing to paste.
-- /auro bug <what is wrong> notes a problem as it happens: the words, what was
-- going on, a self-check and a screenshot.
--
-- Format: !AURORPT1!<checksum>!<LibDeflate print-safe text>, the profile
-- string's serializer and checksum (ProfileShare.lua).

local Checks = { maxKeys = 300, maxKey = 120, maxDetail = 200, throttle = 60, delay = 8 }
engine.Checks = Checks

local Report = { PREFIX = "!AURORPT1!", FORMAT = 1, maxProblems = 80, maxOthers = 10, maxStack = 1200 }
engine.Report = Report

local LEVELS = { pass = "p", warn = "w", fail = "f" }
local LETTERS = { p = true, w = true, f = true }
local SITUATIONS = { "solo", "party", "raid", "world", "instance", "combat" }

local function clean(value, limit)
    if engine.IsSecret(value) or type(value) ~= "string" then return nil end
    value = value:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%c]", " ")
    return value:sub(1, limit)
end

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if not ok or engine.IsSecret(a) then return nil end
    return a, b, c, d
end

-- Store -----------------------------------------------------------------------------

-- The saved results, checked once per session: an entry that is not the
-- shape this file writes is dropped, never trusted.
local function validEntry(entry)
    if type(entry) ~= "table" or type(entry.m) ~= "string" or #entry.m > 64 then return false end
    for _, key in ipairs({ "p", "w", "f", "first", "last", "s" }) do
        local value = entry[key]
        if type(value) ~= "number" or value < 0 or value % 1 ~= 0 or value == math.huge then return false end
    end
    if entry.d ~= nil and (type(entry.d) ~= "string" or #entry.d > Checks.maxDetail) then return false end
    if entry.l ~= nil and not LETTERS[entry.l] then return false end
    if entry.at ~= nil and type(entry.at) ~= "table" then return false end
    for key, value in pairs(entry.at or {}) do
        if type(key) ~= "string" or #key > 16 or value ~= true then return false end
    end
    return true
end

function Checks:Store()
    if self.store then return self.store end
    local Log = engine.Log
    local saved = Log.persistent and type(AuroEngineLog) == "table" and AuroEngineLog or nil
    -- Before the log has loaded, results are kept in memory and not cached,
    -- so the saved ones are not replaced.
    if not Log.ready then
        self.early = self.early or {}
        self.count = self.count or 0
        return self.early
    end
    local store = saved and saved.checks
    if type(store) ~= "table" then store = {} end
    local count = 0
    for key, entry in pairs(store) do
        if type(key) ~= "string" or #key > self.maxKey or not validEntry(entry) then
            store[key] = nil
        else
            count = count + 1
        end
    end
    for key, entry in pairs(self.early or {}) do
        if not store[key] then count = count + 1 end
        store[key] = entry
    end
    if saved then saved.checks = store end
    self.store, self.count, self.early = store, count, nil
    return store
end

-- Where the player is now, as a set of SITUATIONS words.
function Checks:Situation()
    local at = {}
    local members = call(GetNumGroupMembers)
    if call(IsInRaid) then at.raid = true
    elseif type(members) == "number" and members > 0 then at.party = true
    else at.solo = true end
    local inside, kind = call(IsInInstance)
    if inside and type(kind) == "string" and kind ~= "none" then at.instance = true else at.world = true end
    if call(InCombatLockdown) then at.combat = true end
    return at
end

-- The oldest results go first when the store is full.
local function makeRoom(store)
    if Checks.count < Checks.maxKeys then return end
    local oldestKey, oldest
    for key, entry in pairs(store) do
        if not oldest or entry.last < oldest then oldestKey, oldest = key, entry.last end
    end
    if oldestKey then
        store[oldestKey] = nil
        Checks.count = Checks.count - 1
    end
end

-- Records one result. level is "pass", "warn" or "fail" (true and false work
-- too); id names the check within the module and stays the same between
-- versions, so a decoder can find it. detail is kept for the latest warn or
-- fail only.
function Checks:Record(module, id, level, detail)
    if level == true then level = "pass" elseif level == false or level == nil then level = "fail" end
    if not LEVELS[level] then level = "warn" end
    module, id = clean(module, 64), clean(id, self.maxKey)
    if not module or not id or id == "" then return false end
    local key = (module .. ":" .. id):sub(1, self.maxKey)
    local store = self:Store()
    local entry = store[key]
    local now = math.floor(time and time() or 0)
    if not entry then
        makeRoom(store)
        entry = { m = module, p = 0, w = 0, f = 0, first = now, last = now, s = 0 }
        store[key] = entry
        self.count = self.count + 1
    end
    local field = LEVELS[level]
    entry[field] = math.min(entry[field] + 1, 2147483646)
    -- l: the latest result, so a problem since fixed reads as fixed.
    entry.last, entry.s, entry.l = now, engine.Log.session or 0, field
    if level ~= "pass" then entry.d = clean(detail, self.maxDetail) end
    -- A failure goes in the log too, once a session, with what was going on.
    if level == "fail" and engine.Log.ready then
        engine.Log:Once("warn", module, "check.failed", id .. (entry.d and (": " .. entry.d) or ""), "check|" .. key)
    end
    entry.at = entry.at or {}
    for word in pairs(self:Situation()) do entry.at[word] = true end
    return true
end

function engine:Verify(module, id, ok, detail) return Checks:Record(module, id, ok, detail) end
function engine:Seen(module, id) return Checks:Record(module, id, "pass") end

function Checks:Clear()
    local store = self:Store()
    for key in pairs(store) do store[key] = nil end
    self.count = 0
end

-- Automatic checks ------------------------------------------------------------------

-- A self-test line becomes a stable id: numbers are replaced by #, so
-- "3 frame(s)" and "4 frame(s)" are the same check.
local function lineId(message)
    return "test:" .. tostring(message):gsub("%d+", "#"):gsub("%s+", " "):sub(1, 100)
end

-- Each running module's movable frames: a size above zero and the centre on
-- the screen.
local function checkFrames(module)
    local Layout = engine.Layout
    if not Layout or not Layout.GetEntries then return end
    local screenW = engine.SafeNumber(call(UIParent and UIParent.GetWidth, UIParent), 0)
    local screenH = engine.SafeNumber(call(UIParent and UIParent.GetHeight, UIParent), 0)
    for _, entry in ipairs(Layout:GetEntries(module.name)) do
        local spec = entry.spec
        if spec.isActive == nil or call(spec.isActive) then
            local width, height = call(spec.size)
            width, height = engine.SafeNumber(width, -1), engine.SafeNumber(height, -1)
            local id = "frame:" .. spec.label
            if width <= 0 or height <= 0 then
                Checks:Record(module.name, id, "fail", spec.label .. " reports no size.")
            elseif screenW > 0 and screenH > 0 then
                local x, y = call(function() return Layout:CentreOf(spec.get(), width, height) end)
                x, y = engine.SafeNumber(x, 0), engine.SafeNumber(y, 0)
                local onScreen = math.abs(x) <= screenW / 2 and math.abs(y) <= screenH / 2
                Checks:Record(module.name, id, onScreen,
                    spec.label .. " is off screen at " .. math.floor(x) .. ", " .. math.floor(y) .. ".")
            else
                Checks:Record(module.name, id, "pass")
            end
        end
    end
end

-- Blizzard's small floating frames that AuroUI's have been covered by.
-- on: the AuroUI box one is meant to stand on.
local FLOATING = {
    { "QueueStatusButton", "The group finder eye", on = "Minimap" },
    { "DurabilityFrame", "The armor damage figure", on = "Armor damage" },
    { "VehicleSeatIndicator", "The vehicle seats", on = "Vehicle seats" },
    { "GroupLootFrame1", "A loot roll", on = "Loot rolls" },
    { "GroupLootFrame2", "A loot roll", on = "Loot rolls" },
    { "GroupLootFrame3", "A loot roll", on = "Loot rolls" },
    { "GroupLootFrame4", "A loot roll", on = "Loot rolls" },
}
local COVERED = 0.2 -- of the smaller one's area

-- A visible frame's rectangle in screen pixels, or nil.
local function rectOf(frame)
    if type(frame) ~= "table" or call(frame.IsVisible, frame) ~= true then return end
    local left, bottom, width, height = call(frame.GetRect, frame)
    local scale = engine.SafeNumber(call(frame.GetEffectiveScale, frame), 1)
    left, bottom = engine.SafeNumber(left), engine.SafeNumber(bottom)
    width, height = engine.SafeNumber(width, 0), engine.SafeNumber(height, 0)
    if not (left and bottom) or width <= 0 or height <= 0 then return end
    return { left = left * scale, bottom = bottom * scale, width = width * scale, height = height * scale }
end

-- Where a movable frame's saved position puts it, in screen pixels, or nil.
-- A window that is closed is not there to be covered.
local function boxOf(spec)
    if spec.isActive and not call(spec.isActive) then return end
    if spec.isOpen and not call(spec.isOpen) then return end
    local width, height = call(spec.size)
    width, height = engine.SafeNumber(width, 0), engine.SafeNumber(height, 0)
    if width <= 0 or height <= 0 then return end
    local x, y = call(function() return engine.Layout:CentreOf(spec.get(), width, height) end)
    local screenW, screenH = call(UIParent.GetWidth, UIParent), call(UIParent.GetHeight, UIParent)
    x, y = engine.SafeNumber(x), engine.SafeNumber(y)
    screenW, screenH = engine.SafeNumber(screenW), engine.SafeNumber(screenH)
    if not (x and y and screenW and screenH) then return end
    local scale = engine.SafeNumber(call(UIParent.GetEffectiveScale, UIParent), 1)
    return { left = (screenW / 2 + x - width / 2) * scale, bottom = (screenH / 2 + y - height / 2) * scale,
        width = width * scale, height = height * scale }
end

local function share(a, b)
    local width = math.min(a.left + a.width, b.left + b.width) - math.max(a.left, b.left)
    local height = math.min(a.bottom + a.height, b.bottom + b.height) - math.max(a.bottom, b.bottom)
    if width <= 0 or height <= 0 then return 0 end
    return width * height / math.min(a.width * a.height, b.width * b.height)
end

-- Each of those on screen now covers none of AuroUI's movable frames.
function Checks:Overlaps()
    local Layout = engine.Layout
    if not Layout or not Layout.GetEntries then return end
    for _, item in ipairs(FLOATING) do
        local rect = rectOf(_G[item[1]])
        if rect then
            local covered
            for _, module in ipairs(engine:GetModules()) do
                for _, entry in ipairs(module.active and Layout:GetEntries(module.name) or {}) do
                    local spec = entry.spec
                    local own = spec.label ~= item.on and boxOf(spec)
                    if own and share(rect, own) >= COVERED then covered = covered or spec.label end
                end
            end
            self:Record(addonName, "overlap:" .. item[1], covered and "warn" or "pass",
                covered and (item[2] .. " covers " .. covered .. "."))
        end
    end
end

-- Runs every module's self-test and frame checks and records the results.
-- Out of combat only. reason is noted ("login", "combat", "group", "zone",
-- "report").
function Checks:Run(reason)
    if call(InCombatLockdown) or not engine.ace then return false end
    for _, module in ipairs(engine:GetModules()) do
        local name = module.name
        if module.status == "failed" then
            self:Record(name, "started", "fail", module.problem)
        elseif module.status == "ready" then
            self:Record(name, "started", "pass")
            if engine:IsModuleEnabled(name) then
                self:Record(name, "running", module.active == true, "turned on but not running")
            end
            if module.active then
                checkFrames(module)
                if module.options.selfTest then
                    local ok = engine:Protect(name, "module.selfTest", module.options.selfTest, function(level, message)
                        Checks:Record(name, lineId(message), level, message)
                    end)
                    if not ok then self:Record(name, "selfTest", "fail", "the self-test raised an error") end
                end
            end
        end
    end
    engine:Protect(addonName, "checks.overlap", self.Overlaps, self)
    self.lastRun = call(GetTime) or 0
    if engine.Log.persistent and type(AuroEngineLog) == "table" then
        AuroEngineLog.snapshot = engine.Report:Snapshot()
    end
    self:Record(addonName, "run:" .. tostring(reason or "manual"), "pass")
    return true
end

-- Runs a while after something happened, at most once a minute, so a burst
-- of events does one run and the checks never add to a loading screen.
function Checks:Schedule(reason)
    if self.waiting then return end
    local now = call(GetTime) or 0
    if self.lastRun and now - self.lastRun < self.throttle and reason ~= "login" then return end
    if not (C_Timer and C_Timer.After) then return end
    self.waiting = true
    C_Timer.After(self.delay, function()
        Checks.waiting = nil
        engine:Protect(addonName, "checks.run", Checks.Run, Checks, reason)
    end)
end

-- Engine events that prove something ran (LayoutUnlocked true, ModuleEnabled
-- AuroBags, ...). Values that might name a player stay out.
local plainEvents = { LayoutUnlocked = true, LayoutPresetChanged = true, ModuleEnabled = true,
    ModuleDisabled = true, ModuleFailed = true, EditModeChanged = true, SpecChanged = false,
    CapabilityChanged = true, MediaChanged = true, InsetsChanged = true, BottomStackChanged = true,
    LayoutShared = true, LayoutChanged = true }
function Checks:Event(event, detail)
    if not engine.Log or not engine.Log.ready then return end
    local id = "event:" .. event
    if plainEvents[event] and (type(detail) == "string" or type(detail) == "boolean" or type(detail) == "number")
        and not engine.IsSecret(detail) then
        id = id .. " " .. tostring(detail)
    end
    self:Record(addonName, id, "pass")
end

-- A command that ran to the end without an error.
function Checks:Command(command)
    if type(command) == "string" and command:match("^/[%w ]+$") then
        self:Record(addonName, "command:" .. command:sub(1, 60), "pass")
    end
end

local frame = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE" }) do
    pcall(frame.RegisterEvent, frame, event)
end
frame:SetScript("OnEvent", function(_, event, isLogin, isReload)
    if not engine.ace then return end
    if event == "PLAYER_ENTERING_WORLD" then
        Checks:Schedule((isLogin or isReload) and "login" or "zone")
    elseif event == "PLAYER_REGEN_ENABLED" then
        Checks:Schedule("combat")
    else
        Checks:Schedule("group")
    end
end)

-- The report code ---------------------------------------------------------------------

local function copy(value, depth)
    if type(value) ~= "table" then return value end
    if (depth or 0) > 30 then return nil end
    local result = {}
    for key, item in pairs(value) do result[key] = copy(item, (depth or 0) + 1) end
    return result
end

-- This profile's changed settings, engine and modules.
local function settings() return engine.ProfileShare.Collect(engine.profileName) end

-- Other addons that are loaded: names only.
local function otherAddons()
    local list = {}
    local count = C_AddOns and call(C_AddOns.GetNumAddOns)
    if type(count) ~= "number" then return list end
    for i = 1, math.min(count, 400) do
        local name = call(C_AddOns.GetAddOnInfo, i)
        if type(name) == "string" and not name:match("^Auro") and call(C_AddOns.IsAddOnLoaded, i) then
            list[#list + 1] = clean(name, 64)
        end
    end
    table.sort(list)
    return list
end

local function problems()
    local list, Log, others = {}, engine.Log, 0
    for i = #Log.entries, 1, -1 do
        local entry = Log.entries[i]
        local other = entry.module == "Other"
        -- Other addons' problems never crowd out AuroUI's own.
        if (entry.level == "error" or entry.level == "warn") and #list < Report.maxProblems
            and not (other and others >= Report.maxOthers) then
            if other then others = others + 1 end
            list[#list + 1] = { level = entry.level, module = entry.module, event = entry.event,
                message = entry.message, stack = entry.stack:sub(1, Report.maxStack), count = entry.count,
                first = entry.first, last = entry.last, session = entry.session, client = entry.client,
                context = entry.context, trail = entry.trail }
        end
    end
    return list
end

-- Routine log entries, counted by module and event (what ran, and when last).
local function actions()
    local counts = {}
    for _, entry in ipairs(engine.Log.entries) do
        if entry.level == "action" then
            local key = entry.module .. " / " .. entry.event
            local item = counts[key] or { count = 0, last = 0, session = 0 }
            item.count, item.last, item.session = item.count + entry.count, math.max(item.last, entry.last),
                math.max(item.session, entry.session)
            counts[key] = item
        end
    end
    return counts
end

local function profileKind()
    local name = engine.profileName
    if name == "Default" then return "shared Default" end
    local character = call(UnitName, "player")
    if type(character) == "string" and type(name) == "string" and name:find(character, 1, true) then
        return "character"
    end
    return "other"
end

-- The client, the modules' state and what this client lacks.
function Report:Snapshot()
    local version, build, date, interface = call(GetBuildInfo)
    local Diagnostics = engine.Diagnostics
    local modules = {}
    for _, module in ipairs(engine:GetModules()) do
        modules[#modules + 1] = { name = module.name, status = module.status, enabled = engine:IsModuleEnabled(module.name),
            active = module.active == true, problem = clean(module.problem, 200) }
    end
    local missing = {}
    for _, item in ipairs(Diagnostics:MissingAPIs()) do missing[#missing + 1] = item.addon .. ": " .. item.api end
    return {
        kind = "report", format = self.FORMAT, addon = "AuroUI",
        version = engine.version, api = engine.apiVersion,
        client = { version = clean(version, 30), build = clean(build, 30), date = clean(date, 30),
            interface = type(interface) == "number" and interface or nil },
        made = math.floor(time and time() or 0), session = engine.Log.session,
        capture = engine.Log.capture, kept = engine.Log.persistent == true, debug = engine.Log.debug == true,
        now = engine:DescribeContext(), profile = profileKind(),
        layout = engine.Layout and call(engine.Layout.GetActiveLayout, engine.Layout) or nil,
        modules = modules, versions = engine:GetVersions(),
        missingAPIs = missing, missingEvents = Diagnostics:MissingEvents(), addons = otherAddons(),
    }
end

-- Everything the report code holds, as a table.
function Report:Collect()
    Checks:Run("report")
    local report = self:Snapshot()
    report.moduleCheck = engine.Diagnostics:CheckModules()
    report.checks, report.problems, report.actions = copy(Checks:Store()), problems(), actions()
    report.settings = settings()
    return report
end

-- /auro bug: the player saw something wrong. Their words go in the log with
-- the context and the last steps, the self-checks run (after combat they run
-- anyway), and the game takes a screenshot. Works before AuroUI has started.
function Report:Bug(text)
    text = clean(text, 500)
    text = text and text:match("^%s*(.-)%s*$")
    if not text or text == "" then return false, "use /auro bug <what is wrong>, in your own words." end
    -- Each note is its own entry, even the same words again.
    self.bugs = (self.bugs or 0) + 1
    engine.Log:Write("warn", "Player", "bug.note", "#" .. self.bugs .. " " .. text)
    if engine.ace then engine:Protect(addonName, "checks.run", Checks.Run, Checks, "bug") end
    local shot = type(Screenshot) == "function" and C_Timer and C_Timer.After
    -- A moment later, so the chat box has closed.
    if shot then C_Timer.After(0.2, function() pcall(Screenshot) end) end
    return true, "noted" .. (shot and ", with a screenshot" or "")
        .. ". It is saved when you log out or /reload, and is in /auro report code."
end

function Report:Build()
    local Share = engine.ProfileShare
    local ok, text = pcall(function() return Share.Encode(Share.Serialize(Report:Collect()), self.PREFIX) end)
    if not ok then return nil, "The report code could not be made: " .. tostring(text) .. "." end
    engine.Log:Action(addonName, "report.code", "Report code made.")
    return text
end

-- Reads a report code back into its table, or nil and a reason (for tests
-- and dev/tools/report.lua).
function Report:Read(text)
    local Share = engine.ProfileShare
    local payload, problem = Share.Decode(text, "AuroUI report code", self.PREFIX)
    if not payload then return nil, problem end
    local value, reason = Share.Deserialize(payload)
    if type(value) ~= "table" or value.kind ~= "report" then
        return nil, "The report code could not be read" .. (reason and (": " .. reason) or "") .. "."
    end
    return value
end

function Report:Show()
    local text, problem = self:Build()
    if not text then
        print("AuroUI: " .. problem)
        engine.UI.ShowShareProblem("AuroUI report code", problem)
        return nil, problem
    end
    return engine.UI.ShowShare("export", { title = "AuroUI report code",
        note = "Ctrl+C copies it. It holds your client build, AuroUI's settings, self-checks, other addons' names"
            .. " your /auro bug notes and recent errors, other addons' too. Nothing is uploaded.",
        text = text, code = true })
end

-- Retained diagnostics, ported from EverCore's Log. Entries live in their own
-- saved variable (AuroEngineLog), capped at 500 entries / 256 KiB; repeats are
-- counted instead of duplicated, and routine entries are pruned before
-- warnings and errors. Errors from Auro files are captured through BugGrabber
-- (observed, never replaced) or a chained error handler. Nothing is uploaded.
local addonName, engine = ...
local unpack = unpack or table.unpack
local Log = { schema = 1, maxEntries = 500, maxBytes = 262144, entries = {}, bytes = 0, session = 0 }
engine.Log = Log

local levels = { error = true, warn = true, action = true, debug = true }
local fields = { "module", "event", "message", "stack", "client" }
local entryKeys = { level = true, first = true, last = true, session = true, count = true }
for _, key in ipairs(fields) do entryKeys[key] = true end

local function text(value, limit)
    if engine.IsSecret(value) then return "[restricted]" end
    if type(value) ~= "string" then return "[unavailable]" end
    return (value:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):sub(1, limit))
end

local function size(entry)
    local total = 256
    for _, key in ipairs(fields) do total = total + #entry[key] end
    return total
end

local function valid(entry)
    if type(entry) ~= "table" or not levels[entry.level] then return false end
    for key in pairs(entry) do
        if not entryKeys[key] then return false end
    end
    for _, key in ipairs(fields) do
        if type(entry[key]) ~= "string" then return false end
    end
    for _, key in ipairs({ "first", "last", "session", "count" }) do
        local value = entry[key]
        if type(value) ~= "number" or value < 0 or value % 1 ~= 0 or value == math.huge then return false end
    end
    return #entry.module <= 64 and #entry.event <= 64 and #entry.message <= 768 and #entry.stack <= 3072
        and #entry.client <= 64 and entry.count > 0
end

local function now()
    return math.floor(time and time() or 0)
end

function Log:Prune()
    while #self.entries > self.maxEntries or self.bytes > self.maxBytes do
        local index = 1
        for i, entry in ipairs(self.entries) do
            if entry.level == "action" or entry.level == "debug" then index = i; break end
        end
        self.bytes = self.bytes - size(table.remove(self.entries, index))
    end
end

function Log:Write(level, module, event, message, stack)
    assert(levels[level], "AuroEngine: unknown diagnostic level.")
    if level == "debug" and not self.debug then return false end
    module, event = text(module, 64), text(event, 64)
    local time = now()
    local entry = {
        level = level, module = module, event = event, message = text(message, 768),
        stack = type(stack) == "string" and text(stack, 3072) or "",
        first = time, last = time, count = 1, session = self.session, client = self.client or "unavailable",
    }
    for i = #self.entries, 1, -1 do
        local previous = self.entries[i]
        if previous.session ~= self.session then break end
        if previous.level == level and previous.module == module and previous.event == event
            and previous.message == entry.message then
            previous.count, previous.last = math.min(previous.count + 1, 2147483646), time
            table.remove(self.entries, i)
            self.entries[#self.entries + 1] = previous
            return true
        end
    end
    self.entries[#self.entries + 1] = entry
    self.bytes = self.bytes + size(entry)
    self:Prune()
    return true
end

function Log:Error(module, event, message, stack) return self:Write("error", module, event, message, stack) end
function Log:Warn(module, event, message) return self:Write("warn", module, event, message) end
function Log:Action(module, event, message) return self:Write("action", module, event, message) end
function Log:Debug(module, event, message) return self:Write("debug", module, event, message) end

function Log:Trace()
    if type(debugstack) ~= "function" then return "" end
    return debugstack(3, 12, 0) or ""
end

-- Passes an error on to the client's handler (BugSack, or the default
-- dialog) without capturing it a second time.
function Log:Forward(err)
    local previous = self.forwarding
    self.forwarding = err
    local ok, failure = pcall(geterrorhandler(), err)
    self.forwarding = previous
    if not ok then error(failure, 0) end
end

-- Records an error from an Auro file, or one Blizzard raised while running on
-- an Auro module's taint.
function Log:Capture(err, stack)
    if engine.IsSecret(err) or err == self.forwarding or self.capturing then return end
    local message = text(err, 768)
    local module = message:match("[Aa]dd[Oo]ns[\\/](Auro%w+)[\\/]")
        or message:match("^(Auro%w+):")
        or message:match("tainted by '(Auro%w+)'")
    if not module then return end
    self.capturing = true
    self:Error(module, "lua.error", message, type(stack) == "string" and stack or self:Trace())
    self.capturing = nil
end

function Log:InstallCapture()
    if BugGrabber and type(BugGrabber.RegisterCallback) == "function" then
        if not self.bugGrabber then
            BugGrabber.RegisterCallback(self, "BugGrabber_BugGrabbed", function(_, bug)
                if type(bug) == "table" then Log:Capture(bug.message, bug.stack) end
            end)
            self.bugGrabber = true
        end
        self.capture = "BugGrabber"
    elseif not self.handler and type(seterrorhandler) == "function" and type(geterrorhandler) == "function" then
        local previous = geterrorhandler()
        self.handler = function(err, ...)
            if not Log.bugGrabber then Log:Capture(err) end
            return previous(err, ...)
        end
        seterrorhandler(self.handler)
        self.capture = "error handler"
    elseif not self.capture then
        self.capture = "AuroUI calls only"
    end
end

function Log:Init()
    if self.ready then return end
    local early = self.entries
    local saved = AuroEngineLog
    local ok = saved == nil or (type(saved) == "table" and saved.schema == self.schema
        and type(saved.entries) == "table" and type(saved.session) == "number"
        and saved.session >= 0 and saved.session % 1 == 0 and saved.session < 2147483646)
    if ok and saved then
        local count = 0
        for key, entry in pairs(saved.entries) do
            count = count + 1
            if count > self.maxEntries or type(key) ~= "number" or not valid(entry) then ok = false; break end
        end
        if ok and count ~= #saved.entries then ok = false end
    end
    if ok then
        saved = saved or { schema = self.schema, session = 0, entries = {} }
        saved.session = saved.session + 1
        self.entries, self.session, self.persistent = saved.entries, saved.session, true
        AuroEngineLog = saved
    else
        self.entries, self.session, self.persistent = {}, 1, false
        self.storageError = "The diagnostics log could not be read. This session is recorded in memory only;"
            .. " the saved log was not changed."
        print("AuroUI: " .. self.storageError)
    end
    self.bytes = 0
    for _, entry in ipairs(self.entries) do self.bytes = self.bytes + size(entry) end
    self:Prune()
    local version, build = GetBuildInfo and GetBuildInfo()
    self.client = text(text(version, 30) .. " / " .. text(build, 30), 64)
    self.ready = true
    for _, entry in ipairs(early) do
        self:Write(entry.level, entry.module, entry.event, entry.message, entry.stack)
    end
    self:InstallCapture()
    self:Action(addonName, "session.start", "AuroUI session started.")
end

function Log:Count(level)
    local count = 0
    for _, entry in ipairs(self.entries) do
        if not level or entry.level == level then count = count + entry.count end
    end
    return count
end

function Log:Clear()
    for i = #self.entries, 1, -1 do self.entries[i] = nil end
    self.bytes = 0
end

-- A plain-text report, newest first. filter is a level ("error", "warn") or a
-- module name; nil shows everything.
function Log:Report(filter)
    local lines = {
        "AuroUI diagnostics (" .. (engine.version or "unknown version") .. ")",
        "Capture: " .. (self.capture or "not started") .. " | "
            .. (self.persistent and "kept between sessions" or "this session only"),
        "Entries: " .. #self.entries .. "/" .. self.maxEntries .. ". Nothing is uploaded;"
            .. " review the text before sharing it.",
        "",
    }
    for i = #self.entries, 1, -1 do
        local entry = self.entries[i]
        if not filter or entry.level == filter or entry.module:lower() == filter:lower() then
            local stamp = date and date("%Y-%m-%d %H:%M:%S", entry.last) or tostring(entry.last)
            lines[#lines + 1] = stamp .. " [" .. entry.level .. "] " .. entry.module .. " / " .. entry.event
                .. (entry.count > 1 and (" (x" .. entry.count .. ")") or "") .. " | session " .. entry.session
            lines[#lines + 1] = entry.message
            if entry.stack ~= "" then lines[#lines + 1] = entry.stack end
            lines[#lines + 1] = ""
        end
    end
    return table.concat(lines, "\n")
end

-- Logs a failure and passes it to the client's error handler once.
function engine:ReportError(module, event, err)
    Log:Error(module, event, err, Log:Trace())
    Log:Forward(err)
end

-- Runs fn protected. A failure is logged and reported; the caller continues.
function engine:Protect(module, event, fn, ...)
    local count, args = select("#", ...), { ... }
    local result = { xpcall(function() return fn(unpack(args, 1, count)) end, function(err) return err end) }
    if not result[1] then
        self:ReportError(module, event, result[2])
        return false
    end
    return unpack(result)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGOUT")
pcall(frame.RegisterEvent, frame, "ADDON_ACTION_BLOCKED")
pcall(frame.RegisterEvent, frame, "ADDON_ACTION_FORBIDDEN")
local reported = {}
frame:SetScript("OnEvent", function(_, event, addon, action)
    -- Logging out or reloading: saved settings lose their defaults now (AceDB strips them
    -- before the game writes them), so hooks that fire while the UI closes must not read them.
    if event == "PLAYER_LOGOUT" then engine.closing = true end
    if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if type(addon) == "string" and addon:match("^Auro") and type(action) == "string" then
            local combat = InCombatLockdown() and "in combat" or "out of combat"
            Log:Warn(addon, event == "ADDON_ACTION_BLOCKED" and "taint.blocked" or "taint.forbidden",
                action .. " was blocked " .. combat .. ".")
            if not reported[addon .. action] then
                reported[addon .. action] = true
                print("AuroUI: the game blocked an action by " .. addon .. " (" .. action
                    .. "). Reload if that feature stops working.")
            end
        end
    elseif event == "ADDON_LOADED" then
        if addon == addonName then
            Log:Init()
        elseif addon == "!BugGrabber" or addon == "BugGrabber" then
            Log:InstallCapture()
        end
    elseif Log.ready then
        Log:Action(addonName, "session.end", "Logout or reload.")
    end
end)

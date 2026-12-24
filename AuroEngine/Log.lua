-- Retained diagnostics. Entries live in their own
-- saved variable (AuroEngineLog), capped at 500 entries / 256 KiB; repeats are
-- counted instead of duplicated, and routine entries are pruned first,
-- then other addons' problems, then AuroUI's own. Errors from Auro files are captured through BugGrabber
-- (observed, never replaced) or a chained error handler. Errors in Blizzard's
-- own code are kept too, as warnings under "Client": AuroUI hides and moves
-- Blizzard's frames, so it can cause one that names no Auro file. Other
-- addons' errors and blocked actions get one short line each under "Other",
-- so a failure can be put to a name. Nothing is uploaded.
-- Errors and warnings also keep what was going on: a context line (layout,
-- profile, combat, instance, group) and a trail of the last steps AuroUI took
-- (engine events, module switches, messages), so a report explains itself.
local addonName, engine = ...
local unpack = unpack or table.unpack
local Log = { schema = 1, maxEntries = 500, maxBytes = 262144, entries = {}, bytes = 0, session = 0,
    maxTrail = 20, maxPerModule = 40, maxClient = 20, maxOther = 20, maxPerOther = 5, trail = {}, once = {}, distinct = {} }
engine.Log = Log

local levels = { error = true, warn = true, action = true, debug = true }
local fields = { "module", "event", "message", "stack", "client" }
-- Optional text kept with errors and warnings, with their size limits.
local extras = { context = 256, trail = 1024 }
local entryKeys = { level = true, first = true, last = true, session = true, count = true, context = true, trail = true }
for _, key in ipairs(fields) do entryKeys[key] = true end

local function text(value, limit)
    if engine.IsSecret(value) then return "[restricted]" end
    if type(value) ~= "string" then return "[unavailable]" end
    return (value:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):sub(1, limit))
end

local function size(entry)
    local total = 256
    for _, key in ipairs(fields) do total = total + #entry[key] end
    for key in pairs(extras) do total = total + #(entry[key] or "") end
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
    for key, limit in pairs(extras) do
        local value = entry[key]
        if value ~= nil and (type(value) ~= "string" or #value > limit) then return false end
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
        local index, other
        for i, entry in ipairs(self.entries) do
            if entry.level == "action" or entry.level == "debug" then index = i; break end
            if not other and entry.module == "Other" then other = i end
        end
        index = index or other or 1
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
    -- A module stuck in a loop of new failures would push everything else out:
    -- past its share in a session, one warning says so and the rest are dropped.
    if level == "error" or level == "warn" then
        local key = self.session .. ":" .. module
        local seen = (self.distinct[key] or 0) + 1
        self.distinct[key] = seen
        if seen > self.maxPerModule then
            if seen == self.maxPerModule + 1 then
                self.distinct[key] = 0
                self:Write("warn", module, "log.flood", "More than " .. self.maxPerModule
                    .. " different problems this session; later ones were not kept.")
                self.distinct[key] = seen
            end
            return false
        end
        entry.context = text(self:Context(), extras.context)
        if (level == "error" or module == "Client" or module == "Player") and #self.trail > 0 then
            entry.trail = text(table.concat(self.trail, "\n"), extras.trail)
        end
    end
    self.entries[#self.entries + 1] = entry
    self.bytes = self.bytes + size(entry)
    self:Prune()
    return true
end

-- What the game and AuroUI were doing, as one line. Never fails.
function Log:Context()
    if type(engine.DescribeContext) ~= "function" then return "" end
    local ok, line = pcall(engine.DescribeContext, engine)
    return ok and type(line) == "string" and line or ""
end

-- A step on the trail: kept in memory only (the last maxTrail) and attached
-- to the next errors.
function Log:Note(module, message)
    local stamp = date and date("%H:%M:%S") or ""
    local line = (stamp ~= "" and (stamp .. " ") or "") .. text(module, 64) .. ": " .. text(message, 120)
    local trail = self.trail
    if trail[#trail] == line then return end
    trail[#trail + 1] = line
    if #trail > self.maxTrail then table.remove(trail, 1) end
end

-- Writes an entry only the first time its key is seen this session: for
-- facts that stay true (a missing API, an unknown event), not for repeats.
function Log:Once(level, module, event, message, key)
    key = key or (tostring(module) .. "|" .. tostring(event) .. "|" .. tostring(message))
    if self.once[key] then return false end
    self.once[key] = true
    return self:Write(level, module, event, message)
end

-- The Auro addon an error names: its file path, its "AuroX:" prefix, or the
-- addon whose taint it carries. nil when it is not AuroUI's.
function Log:Source(err)
    if engine.IsSecret(err) or type(err) ~= "string" then return nil end
    return err:match("[Aa]dd[Oo]ns[\\/](Auro%w+)[\\/]") or err:match("^(Auro%w+):")
        or err:match("tainted by '(Auro%w+)'")
end

function Log:Error(module, event, message, stack) return self:Write("error", module, event, message, stack) end
function Log:Warn(module, event, message) return self:Write("warn", module, event, message) end
function Log:Action(module, event, message) return self:Write("action", module, event, message) end
-- A module started, on or off. One entry a session holds them all: every login
-- would otherwise push some thirty older entries out of the log.
function Log:Started(module, on)
    local names = self.startedNames or {}
    self.startedNames = names
    names[#names + 1] = module .. (on and "" or " (off)")
    local message = text("Started: " .. table.concat(names, ", ") .. ".", 768)
    local entry = self.startedEntry
    for i = #self.entries, 1, -1 do
        if self.entries[i] == entry then
            self.bytes = self.bytes + #message - #entry.message
            entry.message, entry.last = message, now()
            return true
        end
    end
    self:Action(addonName, "modules.started", message)
    self.startedEntry = self.entries[#self.entries]
    return true
end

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

-- The other addon an error names, in its message or its stack: a file of its
-- own, or its taint. The client can hide a stack (a secret string), which must
-- not be searched.
local function otherAddon(value)
    if engine.IsSecret(value) or type(value) ~= "string" then return nil end
    local taint = value:match("tainted by '([^']+)'")
    if taint and not taint:find("^Auro%u") then return taint end
    for addon in value:gmatch("[Aa]dd[Oo]ns[\\/]([^\\/%s]+)[\\/]") do
        if not addon:find("^Blizzard_") and not addon:find("^Auro%u") then return addon end
    end
end

-- One line for another addon's problem: which addon, and what the game said.
-- A few different ones per addon each session; repeats are counted.
function Log:Other(addon, event, message)
    addon = text(addon, 64)
    message = addon .. ": " .. text(message, 240)
    local seen = self.otherSeen or { count = 0, addons = {} }
    self.otherSeen = seen
    local key = event .. "|" .. message
    if not seen[key] then
        local own = seen.addons[addon] or 0
        if own >= self.maxPerOther or seen.count >= self.maxOther then return false end
        seen[key], seen.addons[addon], seen.count = true, own + 1, seen.count + 1
    end
    return self:Write("warn", "Other", event, message)
end

-- An error in Blizzard's code or a secure snippet that names no addon. Whether
-- AuroUI caused it is for the reader to judge: context and trail help.
function Log:CaptureClient(message, stack)
    local other = otherAddon(message) or otherAddon(stack)
    if other then return self:Other(other, "lua.error", message) end
    self.clientSeen = self.clientSeen or {}
    if not self.clientSeen[message] then
        if (self.clientCount or 0) >= self.maxClient then return end
        self.clientSeen[message], self.clientCount = true, (self.clientCount or 0) + 1
    end
    self:Write("warn", "Client", "lua.error", message, stack)
end

-- Records an error from an Auro file, one Blizzard raised while running on
-- an Auro module's taint, or one in Blizzard's own code.
function Log:Capture(err, stack)
    if engine.IsSecret(err) or err == self.forwarding or self.capturing then return end
    local message = text(err, 768)
    local module = self:Source(message)
    self.capturing = true
    stack = type(stack) == "string" and not engine.IsSecret(stack) and stack or self:Trace()
    -- Protected: a failure in here would leave capturing on, and the log
    -- would miss every later error until a reload.
    local ok, failure
    if module then
        ok, failure = pcall(self.Error, self, module, "lua.error", message, stack)
    else
        ok, failure = pcall(self.CaptureClient, self, message, stack)
    end
    if not ok then pcall(self.Error, self, addonName, "log.failed", failure) end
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
    local version, build
    if type(GetBuildInfo) == "function" then version, build = GetBuildInfo() end
    self.client = text(text(version, 30) .. " / " .. text(build, 30), 64)
    -- A new client build is the first suspect when something stops working.
    local previous = self.persistent and type(AuroEngineLog.client) == "string" and AuroEngineLog.client
    if self.persistent then
        AuroEngineLog.client = self.client
        self.debug = AuroEngineLog.debug == true
    end
    self.ready = true
    for _, entry in ipairs(early) do
        self:Write(entry.level, entry.module, entry.event, entry.message, entry.stack)
    end
    self:InstallCapture()
    self:Action(addonName, "session.start", "AuroUI session started.")
    -- Self-checks (Report.lua): the log and the debug switch outlived /reload.
    if self.persistent and self.session > 1 and engine.Verify then
        local kept = false
        for _, entry in ipairs(self.entries) do
            if entry.session < self.session then kept = true; break end
        end
        engine:Verify(addonName, "log.kept", kept, "no entries from an earlier session")
        if self.debug then engine:Verify(addonName, "log.debugKept", true) end
    end
    if previous and previous ~= self.client then
        self:Action(addonName, "client.changed", "The client changed from " .. previous .. " to " .. self.client .. ".")
    end
end

-- Debug entries (missing events, other details for developers) are kept only
-- while this is on; it is saved with the log.
function Log:SetDebug(on)
    self.debug = on and true or false
    if self.persistent then AuroEngineLog.debug = self.debug or nil end
    self:Action(addonName, "log.debug", self.debug and "Detailed logging on." or "Detailed logging off.")
    return self.debug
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
            if entry.context and entry.context ~= "" then lines[#lines + 1] = "While: " .. entry.context end
            if entry.stack ~= "" then lines[#lines + 1] = entry.stack end
            if entry.trail then lines[#lines + 1] = "Steps before it:\n" .. entry.trail end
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
        elseif Log.ready and type(addon) == "string" and type(action) == "string"
            and not engine.IsSecret(addon) and not engine.IsSecret(action) then
            Log:Other(addon, event == "ADDON_ACTION_BLOCKED" and "taint.blocked" or "taint.forbidden",
                action .. " was blocked " .. (InCombatLockdown() and "in combat" or "out of combat") .. ".")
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

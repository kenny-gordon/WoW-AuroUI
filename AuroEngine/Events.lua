-- Game events and timers for modules, owned per module. Everything registered
-- through a module's handle (the table RegisterModule returns) is removed when
-- the module turns off, and every handler runs protected so one failure never
-- stops the others.
local _, engine = ...

local Handle = {}
engine.ModuleHandle = Handle

-- Chat messages from a module, one style for all: "AuroBags: text".
function Handle:Say(text)
    print(self.name .. ": " .. tostring(text))
end

-- Says the failure of an (ok, failure) pair and passes ok through, so
-- `if handle:Report(engine:SetOption(...)) then` reads as one step.
function Handle:Report(ok, failure)
    if not ok and failure then self:Say(failure) end
    return ok
end

-- The module's own enable and disable commands. The window's switch and
-- /auro enable use the same sentence (engine:ModuleSwitchMessage).
function Handle:SetEnabled(on)
    local ok, state = engine:SetModuleEnabled(self.name, on)
    -- A reload-to-finish has already been said by the engine.
    if not ok or state ~= "reload" then
        print("AuroUI: " .. engine:ModuleSwitchMessage(self.name, on, ok, state))
    end
    return ok, state
end

local frame = CreateFrame("Frame")
local handlers = {} -- event -> list of { owner, fn, units }
-- Events a module asked for that this client does not have: module -> { event = true }.
-- The probe and bug report list them; the log only notes them in debug mode.
engine.missingEvents = {}

frame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    local unit = ...
    for i = 1, #list do
        local entry = list[i]
        if not entry.units or entry.units[unit] then
            engine:Protect(entry.owner.name, event, entry.fn, event, ...)
        end
    end
end)

local function owned(module)
    module.owned = module.owned or { events = {}, timers = {}, tickers = {}, coalesced = {}, debounced = {}, safe = {} }
    return module.owned
end

-- Lists are replaced, never edited, so a dispatch in progress is unaffected.
local function removeHandler(event, owner)
    local list = handlers[event]
    if not list then return end
    local kept = {}
    for _, entry in ipairs(list) do
        if entry.owner ~= owner then kept[#kept + 1] = entry end
    end
    if #kept == 0 then
        handlers[event] = nil
        frame:UnregisterEvent(event)
    else
        handlers[event] = kept
    end
end

local function addHandler(module, event, fn, units)
    assert(type(event) == "string" and event ~= "", "AuroEngine: an event name is required.")
    assert(type(fn) == "function", "AuroEngine: event handlers must be functions.")
    removeHandler(event, module)
    if not handlers[event] then
        -- Not every event exists on every client; registering an unknown one errors.
        if not pcall(frame.RegisterEvent, frame, event) then
            local missing = engine.missingEvents[module.name] or {}
            engine.missingEvents[module.name] = missing
            missing[event] = true
            engine.Log:Debug(module.name, "event.missing", event .. " does not exist on this client.")
            return false
        end
        handlers[event] = {}
    end
    local list = {}
    for i, entry in ipairs(handlers[event]) do list[i] = entry end
    list[#list + 1] = { owner = module, fn = fn, units = units }
    handlers[event] = list
    owned(module).events[event] = true
    return true
end

-- fn(event, ...) runs for every occurrence. Returns false if the client has no
-- such event.
function Handle:RegisterEvent(event, fn)
    return addHandler(self, event, fn)
end

-- Like RegisterEvent, but only for the listed units ("player", or a list).
function Handle:RegisterUnitEvent(event, units, fn)
    local set = {}
    for _, unit in ipairs(type(units) == "table" and units or { units }) do
        assert(type(unit) == "string", "AuroEngine: unit events need unit names.")
        set[unit] = true
    end
    return addHandler(self, event, fn, set)
end

function Handle:UnregisterEvent(event)
    removeHandler(event, self)
    owned(self).events[event] = nil
end

-- Runs fn once after delay seconds. Returns a timer with :Cancel().
function Handle:After(delay, fn)
    assert(type(delay) == "number" and delay >= 0 and type(fn) == "function",
        "AuroEngine: After needs a delay and a function.")
    local timers = owned(self).timers
    local timer
    timer = C_Timer.NewTimer(delay, function()
        timers[timer] = nil
        engine:Protect(self.name, "timer", fn)
    end)
    timers[timer] = true
    return timer
end

-- A repeating ticker that sleeps: it stops when fn returns false, and calling
-- Ticker again with the same name wakes it. Calling it while it runs keeps the
-- running one (with the new function).
function Handle:Ticker(name, interval, fn)
    assert(type(name) == "string" and type(interval) == "number" and interval > 0 and type(fn) == "function",
        "AuroEngine: Ticker needs a name, an interval and a function.")
    local tickers = owned(self).tickers
    local current = tickers[name]
    if current and current.interval == interval then
        current.fn = fn
        return
    end
    if current then current.ticker:Cancel() end
    local state = { interval = interval, fn = fn }
    state.ticker = C_Timer.NewTicker(interval, function()
        local ok, keep = engine:Protect(self.name, "ticker:" .. name, state.fn)
        if not ok or keep == false then
            state.ticker:Cancel()
            if tickers[name] == state then tickers[name] = nil end
        end
    end)
    tickers[name] = state
end

function Handle:StopTicker(name)
    local tickers = owned(self).tickers
    if tickers[name] then
        tickers[name].ticker:Cancel()
        tickers[name] = nil
    end
end

function Handle:IsTicking(name)
    return owned(self).tickers[name] ~= nil
end

-- Collapses a burst of calls into one run, delay seconds (default 0) after
-- the first call. The latest fn wins.
function Handle:Coalesce(key, fn, delay)
    assert(type(key) == "string" and type(fn) == "function", "AuroEngine: Coalesce needs a key and a function.")
    local coalesced = owned(self).coalesced
    local pending = coalesced[key]
    if pending then
        pending.fn = fn
        return
    end
    pending = { fn = fn }
    coalesced[key] = pending
    pending.timer = C_Timer.NewTimer(delay or 0, function()
        coalesced[key] = nil
        engine:Protect(self.name, "coalesce:" .. key, pending.fn)
    end)
end

-- Runs fn once the calls stop: delay seconds after the latest call. Each call
-- restarts the wait, and the latest fn wins.
function Handle:Debounce(key, fn, delay)
    assert(type(key) == "string" and type(fn) == "function" and type(delay) == "number" and delay >= 0,
        "AuroEngine: Debounce needs a key, a function and a delay.")
    local debounced = owned(self).debounced
    local pending = debounced[key]
    if pending then pending.timer:Cancel() end
    pending = { fn = fn }
    debounced[key] = pending
    pending.timer = C_Timer.NewTimer(delay, function()
        if debounced[key] ~= pending then return end
        debounced[key] = nil
        engine:Protect(self.name, "debounce:" .. key, pending.fn)
    end)
end

-- WhenSafe for this module: removed if the module turns off first.
function Handle:WhenSafe(key, work)
    local full = self.name .. ":" .. key
    owned(self).safe[full] = true
    return engine:WhenSafe(full, work)
end

function Handle:Protect(event, fn, ...)
    return engine:Protect(self.name, event, fn, ...)
end

function Handle:Log(level, event, message)
    return engine.Log:Write(level, self.name, event, message)
end

function Handle:IsEnabled()
    return self.active == true
end

-- Removes everything the module registered through its handle.
function engine:ReleaseModule(module)
    -- Blizzard frames the module hid or placed go back to Blizzard.
    if self.Cleaner then self.Cleaner:ReleaseOwner(module.name) end
    if self.Layout and self.Layout.ReleaseNativeOwner then self.Layout:ReleaseNativeOwner(module.name) end
    if self.Layout and self.Layout.ReleaseShared then self.Layout:ReleaseShared(module.name) end
    if self.ClickFrames then self.ClickFrames:ReleaseOwner(module.name) end
    local resources = module.owned
    if not resources then return end
    for event in pairs(resources.events) do removeHandler(event, module) end
    for timer in pairs(resources.timers) do timer:Cancel() end
    for _, state in pairs(resources.tickers) do state.ticker:Cancel() end
    for _, pending in pairs(resources.coalesced) do pending.timer:Cancel() end
    for _, pending in pairs(resources.debounced) do pending.timer:Cancel() end
    for key in pairs(resources.safe) do self:CancelSafe(key) end
    module.owned = nil
end

-- Number of handlers for an event (for tests and /auro diagnostics).
function engine:CountEventHandlers(event)
    return handlers[event] and #handlers[event] or 0
end


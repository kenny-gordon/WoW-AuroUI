local addonName, engine = ...
_G.AuroEngine = engine
engine.apiVersion = 1

-- Engine events (ProfileChanged, SpecChanged, ...) through CallbackHandler.
-- engine:On returns a function that removes the listener. A failing listener
-- is logged under the addon its error names and the others still run.
local holder = {}
local registry = LibStub("CallbackHandler-1.0"):New(holder)

local unpack = unpack or table.unpack
local function listen(event, fn, ...)
    local count, args = select("#", ...), { ... }
    local ok, err = xpcall(function() return fn(unpack(args, 1, count)) end, function(failure) return failure end)
    if not ok then
        engine:ReportError(engine.Log:Source(err) or "AuroEngine", "on:" .. event, err)
    end
end

function engine:On(event, fn)
    assert(type(event) == "string" and event ~= "", "AuroEngine: an event name is required.")
    assert(type(fn) == "function", "AuroEngine: event listeners must be functions.")
    local owner = {}
    holder.RegisterCallback(owner, event, function(_, ...) listen(event, fn, ...) end)
    return function() holder.UnregisterCallback(owner, event) end
end

function engine:Fire(event, ...)
    if self.Log then
        local detail = ...
        -- Profile names are often character names; they stay out of the trail.
        local plain = event ~= "ProfileChanged" and (type(detail) == "string" or type(detail) == "number")
            and not self.IsSecret(detail)
        self.Log:Note("AuroEngine", plain and (event .. " " .. detail) or event)
    end
    if self.Checks then pcall(self.Checks.Event, self.Checks, event, (...)) end
    registry:Fire(event, ...)
end

local events = CreateFrame("Frame")
engine.events = events
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == addonName then
        events:UnregisterEvent("ADDON_LOADED")
        if IsLoggedIn and IsLoggedIn() then engine:OnLogin() end
    elseif event == "PLAYER_LOGIN" then
        engine:OnLogin()
    elseif event == "PLAYER_REGEN_ENABLED" then
        engine:RunPendingModules()
        engine:RunSafeWork()
    end
end)

function engine:UpdateCombatEvent()
    if self:HasPendingModules() or self:HasSafeWork() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        events:UnregisterEvent("PLAYER_REGEN_ENABLED")
    end
end

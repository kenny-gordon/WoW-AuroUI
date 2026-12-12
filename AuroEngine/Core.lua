local addonName, engine = ...
_G.AuroEngine = engine
engine.apiVersion = 3

-- Engine events (ProfileChanged, SpecChanged, ...) through CallbackHandler.
-- engine:On returns a function that removes the listener.
local holder = {}
local registry = LibStub("CallbackHandler-1.0"):New(holder)

function engine:On(event, fn)
    assert(type(event) == "string" and event ~= "", "AuroEngine: an event name is required.")
    assert(type(fn) == "function", "AuroEngine: event listeners must be functions.")
    local owner = {}
    holder.RegisterCallback(owner, event, function(_, ...) fn(...) end)
    return function() holder.UnregisterCallback(owner, event) end
end

function engine:Fire(event, ...)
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

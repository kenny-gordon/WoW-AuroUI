local addonName, engine = ...
_G.AuroEngine = engine
engine.apiVersion = 1

local events = CreateFrame("Frame")
engine.events = events
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == addonName then
        events:UnregisterEvent("ADDON_LOADED")
        if IsLoggedIn and IsLoggedIn() then
            engine:InitializeDatabase()
            engine:OnLogin()
        end
    elseif event == "PLAYER_LOGIN" then
        if not engine.db then engine:InitializeDatabase() end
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

local addonName, bars = ...
local engine = AuroEngine
local events = CreateFrame("Frame")

local function apply()
    if bars.db.enabled then
        events:RegisterEvent("ADDON_LOADED")
        events:RegisterEvent("UPDATE_BINDINGS")
    else
        events:UnregisterEvent("ADDON_LOADED")
        events:UnregisterEvent("UPDATE_BINDINGS")
    end
    bars:Apply()
end

events:SetScript("OnEvent", function()
    engine:WhenSafe(addonName .. ":enabled", apply)
end)

local function onCommand(rest)
    local command = rest:lower()
    if command == "enable" or command == "disable" then
        bars.db.enabled = command == "enable"
        local applied = engine:WhenSafe(addonName .. ":enabled", apply)
        print("AuroBars: " .. (applied and "updated." or "change will apply after combat."))
    else
        print("AuroBars: use /auro bars enable or /auro bars disable for short hotkeys.")
    end
end

engine:RegisterModule(addonName, {
    minApi = 3,
    defaults = { enabled = false },
    command = "bars",
    description = "Configure AuroBars' early native action-button preview.",
    settings = {
        { type = "header", label = "Hotkeys" },
        { type = "toggle", label = "Shorten hotkeys",
          description = "Shortens modifiers and common key names on Blizzard action buttons; bars remain native.",
          get = function() return bars.db.enabled end,
          set = function(value) onCommand(value and "enable" or "disable") end },
    },
    controls = {
        { label = function() return bars.db.enabled and "Disable" or "Enable" end,
          action = function() onCommand(bars.db.enabled and "disable" or "enable") end },
    },
    setup = function(settings)
        bars.db = settings
        apply()
    end,
    onProfile = function(settings)
        bars.db = settings
        engine:WhenSafe(addonName .. ":enabled", apply)
    end,
    onCommand = onCommand,
})

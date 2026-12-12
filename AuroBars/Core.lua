local addonName, bars = ...
local engine = AuroEngine
local handle

-- Hotkey text belongs to Blizzard's action buttons, so changes wait for combat
-- to end. One key: the latest on/off state wins.
local function apply()
    engine:WhenSafe(addonName .. ":apply", function() bars:Apply() end)
end

local function setEnabled(enabled)
    local ok, state = engine:SetModuleEnabled(addonName, enabled)
    if not ok then
        print("AuroBars: " .. state)
    else
        print("AuroBars: " .. (InCombatLockdown() and "change will apply after combat." or "updated."))
    end
end

local function onCommand(rest)
    local command = rest:lower()
    if command == "enable" or command == "disable" then
        setEnabled(command == "enable")
    else
        print("AuroBars: use /auro bars enable or /auro bars disable for short hotkeys.")
    end
end

handle = engine:RegisterModule(addonName, {
    minApi = 3,
    version = 2,
    enabledByDefault = false,
    defaults = {},
    -- Version 1 kept the on/off flag in AuroBars' own settings; the engine now
    -- keeps it per profile.
    migrate = function(data, from)
        if from < 2 then
            if type(data.enabled) == "boolean" and engine.settings then
                engine.settings.modules[addonName] = data.enabled
            end
            data.enabled = nil
        end
    end,
    category = "Combat",
    command = "bars",
    description = "Configure AuroBars' early native action-button preview.",
    settings = {
        { type = "header", label = "Hotkeys" },
        { type = "toggle", label = "Shorten hotkeys",
          description = "Shortens modifiers and common key names on Blizzard action buttons; bars remain native.",
          get = function() return engine:IsModuleEnabled(addonName) end,
          set = setEnabled },
    },
    controls = {
        { label = function() return engine:IsModuleEnabled(addonName) and "Disable" or "Enable" end,
          action = function() setEnabled(not engine:IsModuleEnabled(addonName)) end },
    },
    setup = function(settings)
        bars.db = settings
    end,
    onEnable = function()
        bars.active = true
        -- Buttons created later (other addons, new bars) and rebinding.
        handle:RegisterEvent("ADDON_LOADED", apply)
        handle:RegisterEvent("UPDATE_BINDINGS", apply)
        apply()
    end,
    onDisable = function()
        bars.active = false
        apply()
    end,
    onProfile = function(settings)
        bars.db = settings
    end,
    onCommand = onCommand,
})

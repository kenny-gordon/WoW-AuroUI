local addonName, frames = ...
local engine = AuroEngine
local db, handle
local positions, unitDefaults = {}, {}
for _, info in ipairs(frames.units) do
    positions[info.unit] = { x = info.x, y = info.y }
    unitDefaults[info.unit] = { enabled = true, width = 200, height = 36 }
end

-- Shows (or hides) the preview to match the module's on/off state.
local function apply(shown)
    if shown == nil then shown = handle:IsEnabled() end
    frames:Apply(db, shown)
    engine.Layout:Refresh()
end

-- Keyed settings call this after saving; the engine defers it past combat.
local function refresh()
    if handle:IsEnabled() then apply(true) else engine.Layout:Refresh() end
end

local function report(ok, failure)
    if not ok then print("AuroFrames: " .. failure) end
    return ok
end

local function validate(settings)
    for _, info in ipairs(frames.units) do
        local unit = settings.units[info.unit]
        assert(unit.width >= 150 and unit.width <= 400 and unit.width % 1 == 0
            and unit.height >= 24 and unit.height <= 100 and unit.height % 1 == 0,
            "AuroFrames: invalid saved dimensions for " .. info.unit .. ".")
    end
end

local function resetPositions()
    if report(engine.Layout:Reset(addonName)) then print("AuroFrames: positions reset.") end
end

local function setEnabled(enabled)
    local ok, state = engine:SetModuleEnabled(addonName, enabled)
    if not report(ok, state) then return end
    print("AuroFrames: " .. (state == "combat" and "change will apply after combat." or "updated."))
end

local function onCommand(rest)
    local command = rest:lower()
    if command == "enable" or command == "disable" then
        setEnabled(command == "enable")
    elseif command == "values" then
        report(engine:SetOption(addonName, "showHealthText", not db.showHealthText))
        print("AuroFrames: " .. (InCombatLockdown() and "change will apply after combat." or "updated."))
    elseif command == "unlock" or command == "lock" then
        if command == "unlock" and not handle:IsEnabled() then
            print("AuroFrames: enable the preview before moving its frames.")
            return
        end
        report(engine.Layout:SetUnlocked(command == "unlock"))
    elseif command == "reset" then
        resetPositions()
    else
        print("AuroFrames: use /auro frames enable, disable, values, unlock, lock, or reset. Blizzard frames remain visible.")
    end
end

local settings = {
    { type = "header", label = "General" },
    { type = "toggle", label = "Enable unit frame preview",
      description = "Blizzard frames remain visible while AuroFrames is in development.",
      get = function() return engine:IsModuleEnabled(addonName) end,
      set = setEnabled },
    { type = "toggle", key = "showHealthText", label = "Show health values",
      description = "Show current and maximum health. Unit status remains visible when known.",
      apply = refresh, safe = true },
    { type = "button", label = "Reset positions", confirm = true,
      description = "Return AuroFrames' frames to their default positions. Move them from the Layout page or /auro unlock.",
      action = resetPositions },
}
for _, info in ipairs(frames.units) do
    local unit = info.unit
    local name = info.label or info.name
    settings[#settings + 1] = { type = "header", label = name }
    settings[#settings + 1] = { type = "toggle", key = "units." .. unit .. ".enabled",
        label = "Show " .. name .. " frame", apply = refresh, safe = true }
    settings[#settings + 1] = { type = "range", key = "units." .. unit .. ".width",
        label = "Width", min = 150, max = 400, step = 1, apply = refresh, safe = true }
    settings[#settings + 1] = { type = "range", key = "units." .. unit .. ".height",
        label = "Height", min = 24, max = 100, step = 1, apply = refresh, safe = true }
end
settings[#settings + 1] = { type = "header", label = "Indicators" }
settings[#settings + 1] = { type = "toggle", key = "showRaidTarget", label = "Show raid target markers",
    description = "Display raid target markers on the unit frames.", apply = refresh, safe = true }
settings[#settings + 1] = { type = "toggle", key = "showCastBars", label = "Show cast bars",
    description = "Display casts and channels below the preview unit frames.", apply = refresh, safe = true }

handle = engine:RegisterModule(addonName, {
    minApi = 3,
    secure = true,
    version = 2,
    enabledByDefault = false,
    -- The page ends with Appearance: follow the suite or use a custom look.
    appearance = true,
    defaults = { showHealthText = true, showRaidTarget = true, showCastBars = true,
        positions = positions, units = unitDefaults },
    -- Version 1 kept the preview's on/off flag in AuroFrames' own settings;
    -- the engine now keeps it per profile.
    migrate = function(data, from)
        if from < 2 then
            if type(data.enabled) == "boolean" and engine.settings then
                engine.settings.modules[addonName] = data.enabled
            end
            data.enabled = nil
        end
    end,
    category = "Frames",
    command = "frames",
    description = "Configure AuroFrames' early unit-frame preview. Blizzard frames remain visible.",
    settings = settings,
    controls = {
        { label = function() return engine:IsModuleEnabled(addonName) and "Disable" or "Enable" end,
          action = function() onCommand(engine:IsModuleEnabled(addonName) and "disable" or "enable") end },
        { label = function() return engine.Layout:IsUnlocked() and "Lock" or "Move" end,
          action = function() onCommand(engine.Layout:IsUnlocked() and "lock" or "unlock") end },
        { label = function() return db.showHealthText and "Hide HP" or "Show HP" end,
          action = function() onCommand("values") end },
    },
    setup = function(settings)
        validate(settings)
        db = settings
        for _, info in ipairs(frames.units) do
            local unit = info.unit
            engine.Layout:Register(addonName, unit, {
                label = info.label or info.name,
                default = { x = info.x, y = info.y },
                get = function() return db.positions[unit] end,
                size = function() return db.units[unit].width, db.units[unit].height end,
                isActive = function() return handle:IsEnabled() and db.units[unit].enabled end,
                apply = function() frames:ApplyPositions(db) end,
            })
        end
    end,
    onEnable = function() apply(true) end,
    onDisable = function() apply(false) end,
    -- A new profile is active: frames, positions and sizes follow it. The
    -- engine turns the preview on or off afterwards to match the profile.
    onProfile = function(settings)
        validate(settings)
        db = settings
        if handle:IsEnabled() then engine:WhenSafe(addonName .. ":profile", function() apply() end) end
    end,
    onCommand = onCommand,
})

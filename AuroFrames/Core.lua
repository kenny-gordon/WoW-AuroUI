local addonName, frames = ...
local engine = AuroEngine
local db
local positions, unitDefaults = {}, {}
for _, info in ipairs(frames.units) do
    positions[info.unit] = { x = info.x, y = info.y }
    unitDefaults[info.unit] = { enabled = true, width = 200, height = 36 }
end

local function apply()
    frames:Apply(db)
    frames:RefreshMovers()
end

local function onCommand(rest)
    local command = rest:lower()
    if command == "enable" or command == "disable" or command == "values" then
        if command == "values" then
            db.showHealthText = not db.showHealthText
        else
            db.enabled = command == "enable"
        end
        frames:RefreshMovers()
        local applied = engine:WhenSafe(addonName .. ":enabled", apply)
        print("AuroFrames: " .. (applied and "updated." or "change will apply after combat."))
    elseif command == "unlock" or command == "lock" then
        frames:SetMoversUnlocked(command == "unlock")
    elseif command == "reset" then
        frames:ResetPositions()
        print("AuroFrames: positions reset" .. (InCombatLockdown() and "; changes will apply after combat." or "."))
    else
        print("AuroFrames: use /auro frames enable, disable, values, unlock, lock, or reset. Blizzard frames remain visible.")
    end
end

local settings = {
    { type = "header", label = "General" },
    { type = "toggle", label = "Enable unit frame preview",
      description = "Blizzard frames remain visible while AuroFrames is in development.",
      get = function() return db.enabled end,
      set = function(value) onCommand(value and "enable" or "disable") end },
    { type = "toggle", label = "Show health values",
      description = "Show current and maximum health. Unit status remains visible when known.",
      get = function() return db.showHealthText end,
      set = function(value) if db.showHealthText ~= value then onCommand("values") end end },
    { type = "toggle", label = "Unlock frame movers",
      description = "Move each enabled frame independently. Movers hide during combat.",
      get = function() return frames:AreMoversUnlocked() end,
      set = function(value) frames:SetMoversUnlocked(value) end },
}
local function setUnitSetting(unit, key, value)
    db.units[unit][key] = value
    frames:RefreshMovers()
    engine:WhenSafe(addonName .. ":enabled", apply)
end
for _, info in ipairs(frames.units) do
    local unit = info.unit
    local name = info.label or info.name
    settings[#settings + 1] = { type = "header", label = name }
    settings[#settings + 1] = {
        type = "toggle", label = "Show " .. name .. " frame",
        get = function() return db.units[unit].enabled end,
        set = function(value) setUnitSetting(unit, "enabled", value) end,
    }
    settings[#settings + 1] = {
        type = "range", label = "Width", min = 150, max = 400, step = 1,
        get = function() return db.units[unit].width end,
        set = function(value) setUnitSetting(unit, "width", value) end,
    }
    settings[#settings + 1] = {
        type = "range", label = "Height", min = 24, max = 100, step = 1,
        get = function() return db.units[unit].height end,
        set = function(value) setUnitSetting(unit, "height", value) end,
    }
end
settings[#settings + 1] = { type = "header", label = "Indicators" }
settings[#settings + 1] = {
    type = "toggle", label = "Show raid target markers",
    description = "Display raid target markers on the unit frames.",
    get = function() return db.showRaidTarget end,
    set = function(value)
        db.showRaidTarget = value
        engine:WhenSafe(addonName .. ":enabled", apply)
    end,
}
settings[#settings + 1] = {
    type = "toggle", label = "Show cast bars",
    description = "Display casts and channels below the preview unit frames.",
    get = function() return db.showCastBars end,
    set = function(value)
        db.showCastBars = value
        engine:WhenSafe(addonName .. ":enabled", apply)
    end,
}

engine:RegisterModule(addonName, {
    minApi = 1,
    secure = true,
    defaults = { enabled = false, showHealthText = true, showRaidTarget = true, showCastBars = true,
        positions = positions, units = unitDefaults },
    command = "frames",
    description = "Configure AuroFrames' early unit-frame preview. Blizzard frames remain visible.",
    settings = settings,
    controls = {
        { label = function() return db.enabled and "Disable" or "Enable" end,
          action = function() onCommand(db.enabled and "disable" or "enable") end },
        { label = function() return frames:AreMoversUnlocked() and "Lock" or "Move" end,
          action = function() onCommand(frames:AreMoversUnlocked() and "lock" or "unlock") end },
        { label = function() return db.showHealthText and "Hide HP" or "Show HP" end,
          action = function() onCommand("values") end },
    },
    setup = function(settings)
        for _, info in ipairs(frames.units) do
            local unit = settings.units[info.unit]
            assert(unit.width >= 150 and unit.width <= 400 and unit.width % 1 == 0
                and unit.height >= 24 and unit.height <= 100 and unit.height % 1 == 0,
                "AuroFrames: invalid saved dimensions for " .. info.unit .. ".")
        end
        db = settings
        frames:InitializeMovers(db)
        apply()
    end,
    onCommand = onCommand,
})

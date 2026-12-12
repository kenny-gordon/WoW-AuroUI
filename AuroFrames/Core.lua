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
    engine.Layout:Refresh()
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

local function onCommand(rest)
    local command = rest:lower()
    if command == "enable" or command == "disable" or command == "values" then
        if command == "values" then
            db.showHealthText = not db.showHealthText
        else
            db.enabled = command == "enable"
        end
        local applied = engine:WhenSafe(addonName .. ":enabled", apply)
        print("AuroFrames: " .. (applied and "updated." or "change will apply after combat."))
    elseif command == "unlock" or command == "lock" then
        if command == "unlock" and not db.enabled then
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
      get = function() return db.enabled end,
      set = function(value) onCommand(value and "enable" or "disable") end },
    { type = "toggle", label = "Show health values",
      description = "Show current and maximum health. Unit status remains visible when known.",
      get = function() return db.showHealthText end,
      set = function(value) if db.showHealthText ~= value then onCommand("values") end end },
    { type = "button", label = "Reset positions", confirm = true,
      description = "Return AuroFrames' frames to their default positions. Move them from the Layout page or /auro unlock.",
      action = resetPositions },
}
local function setUnitSetting(unit, key, value)
    db.units[unit][key] = value
    engine:WhenSafe(addonName .. ":enabled", apply)
    engine.Layout:Refresh()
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
    minApi = 3,
    secure = true,
    defaults = { enabled = false, showHealthText = true, showRaidTarget = true, showCastBars = true,
        positions = positions, units = unitDefaults },
    command = "frames",
    description = "Configure AuroFrames' early unit-frame preview. Blizzard frames remain visible.",
    settings = settings,
    controls = {
        { label = function() return db.enabled and "Disable" or "Enable" end,
          action = function() onCommand(db.enabled and "disable" or "enable") end },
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
                isActive = function() return db.enabled and db.units[unit].enabled end,
                apply = function() frames:ApplyPositions(db) end,
            })
        end
        apply()
    end,
    -- A new profile is active: frames, positions and sizes follow it.
    onProfile = function(settings)
        db = settings
        validate(settings)
        engine:WhenSafe(addonName .. ":enabled", apply)
    end,
    onCommand = onCommand,
})

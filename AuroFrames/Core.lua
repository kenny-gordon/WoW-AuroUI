-- AuroFrames: settings, migrations and module registration (/auro frames).
local addonName, frames = ...
local engine = AuroEngine
local UnitFrame = engine.UnitFrame
local db, handle

local LIMITS = {
    width = { 60, 400 }, height = { 16, 120 }, powerHeight = { 0, 30 }, textSize = { 8, 18 }, nameLength = { 0, 40 },
}
local CHOICES = {
    display = frames.displays, healthFormat = UnitFrame.formats, powerFormat = UnitFrame.formats,
    numberStyle = UnitFrame.numberStyles, healthColor = UnitFrame.healthColors,
    healthBackground = UnitFrame.healthBackgrounds, tooltip = UnitFrame.tooltipModes,
}

local function copy(position)
    return { point = position.point, relPoint = position.relPoint, x = position.x, y = position.y,
        stack = position.stack }
end

local positions, unitDefaults = {}, {}
for _, info in ipairs(frames.units) do
    positions[info.unit] = copy(info.position)
    unitDefaults[info.unit] = {
        display = "ever", width = info.width, height = info.height, powerHeight = info.powerHeight,
        textSize = info.textSize or 11, healthFormat = "missing", powerFormat = "none", numberStyle = "short",
        healthCustom = "[cur] / [max]", powerCustom = "[cur]", healthColor = "class",
        healthBackground = "auto", nameLength = 0, tooltip = "always",
    }
end

local defaults = {
    textStyle = "blizzard", showValues = true, showRaidTarget = true, showCastBars = true,
    fader = { enabled = false, alpha = 30, focus = false },
    positions = positions, units = unitDefaults,
}

local function listed(choices, value)
    for _, choice in ipairs(choices) do
        if choice.value == value then return true end
    end
    return false
end

-- A damaged saved value (edited by hand, or from a bad import) goes back to
-- its default instead of stopping the module, and is logged.
local function repair(settings)
    local fixed = {}
    for _, info in ipairs(frames.units) do
        local unit, saved, stock = info.unit, settings.units[info.unit], unitDefaults[info.unit]
        for key, range in pairs(LIMITS) do
            local value = saved[key]
            if type(value) ~= "number" or value % 1 ~= 0 or value < range[1] or value > range[2] then
                saved[key] = stock[key]
                fixed[#fixed + 1] = unit .. "." .. key
            end
        end
        if saved.powerHeight > saved.height - 8 then
            saved.powerHeight = math.min(stock.powerHeight, saved.height - 8)
            fixed[#fixed + 1] = unit .. ".powerHeight"
        end
        for key, choices in pairs(CHOICES) do
            if not listed(choices, saved[key]) then
                saved[key] = stock[key]
                fixed[#fixed + 1] = unit .. "." .. key
            end
        end
        if not engine.Layout:IsValidPosition(settings.positions[unit]) then
            settings.positions[unit] = copy(info.position)
            fixed[#fixed + 1] = unit .. ".position"
        end
    end
    if not listed(UnitFrame.textStyles, settings.textStyle) then
        settings.textStyle = defaults.textStyle
        fixed[#fixed + 1] = "textStyle"
    end
    local fader = settings.fader
    if type(fader.alpha) ~= "number" or fader.alpha < 0 or fader.alpha > 100 then
        fader.alpha = defaults.fader.alpha
        fixed[#fixed + 1] = "fader.alpha"
    end
    if #fixed > 0 then
        engine.Log:Warn(addonName, "settings.repair", "Restored defaults for damaged settings: "
            .. table.concat(fixed, ", ") .. ".")
    end
    return fixed
end
frames.Repair = function(_, settings) return repair(settings) end

-- Shows (or hides) every frame to match the module's on/off state.
local function apply(shown)
    if shown == nil then shown = handle:IsEnabled() end
    frames:Apply(db, shown)
    frames:ApplyFader()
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
        report(engine:SetOption(addonName, "showValues", not db.showValues))
        print("AuroFrames: " .. (InCombatLockdown() and "change will apply after combat." or "updated."))
    elseif command == "unlock" or command == "lock" then
        if command == "unlock" and not handle:IsEnabled() then
            print("AuroFrames: turn AuroFrames on before moving its frames.")
            return
        end
        report(engine.Layout:SetUnlocked(command == "unlock"))
    elseif command == "reset" then
        resetPositions()
    else
        print("AuroFrames: use /auro frames enable, disable, values, unlock, lock, or reset.")
    end
end

-- Settings ------------------------------------------------------------------------------

-- The page shows one frame's settings at a time; a search shows them all.
local editing = "player"
local unitChoices = {}
for _, info in ipairs(frames.units) do unitChoices[#unitChoices + 1] = { value = info.unit, label = info.label } end

local settings = {
    { type = "header", label = "General" },
    { type = "toggle", label = "Use AuroFrames",
      description = "Replace Blizzard's player, target, focus and pet frames with AuroUI's. Each frame's type "
          .. "below can keep Blizzard's instead. Turning this off gives Blizzard's frames back.",
      get = function() return engine:IsModuleEnabled(addonName) end,
      set = setEnabled },
    { type = "select", key = "textStyle", label = "Text style", choices = UnitFrame.textStyles,
      description = "Blizzard's font keeps the look of Blizzard's frames. Follow Appearance uses the font, "
          .. "outline and shadow chosen under Appearance.", apply = refresh, safe = true },
    { type = "toggle", key = "showValues", label = "Show health and power text",
      description = "Off hides every frame's numbers; known status (Dead, Offline) still shows.",
      apply = refresh, safe = true },
    { type = "toggle", key = "showRaidTarget", label = "Show raid target markers",
      description = "Show raid target markers beside the frames.", apply = refresh, safe = true },
    { type = "toggle", key = "showCastBars", label = "Show cast bars",
      description = "Show casts and channels above the target and focus frames.", apply = refresh, safe = true },
    { type = "button", label = "Reset positions", confirm = true,
      description = "Return AuroFrames' frames to their default positions. Move them from the Layout page or /auro unlock.",
      action = resetPositions },
    { type = "header", label = "Fading" },
    { type = "toggle", key = "fader.enabled", label = "Fade player and pet out of combat",
      description = "They come back in combat, with a target, while casting, when hurt and while hovered.",
      apply = refresh, safe = true },
    { type = "range", key = "fader.alpha", label = "Faded opacity", min = 0, max = 100, step = 5,
      format = function(value) return value .. "%" end, apply = refresh, safe = true },
    { type = "toggle", key = "fader.focus", label = "Fade the focus frame too", advanced = true,
      apply = refresh, safe = true },
    { type = "header", label = "Frames" },
    { type = "select", label = "Edit frame", choices = unitChoices,
      description = "Choose the frame whose settings show below.",
      get = function() return editing end,
      set = function(value)
          editing = value
          engine:RefreshOptions()
      end },
}

local function add(setting)
    settings[#settings + 1] = setting
    return setting
end

for _, info in ipairs(frames.units) do
    local unit = info.unit
    local prefix = "units." .. unit .. "."
    local function hidden() return editing ~= unit end
    local function format(power)
        return function() return db.units[unit][power and "powerFormat" or "healthFormat"] ~= "custom" end
    end
    -- A power bar always leaves the health bar at least 8 high.
    local function applyFrame(_, saved)
        local own = saved.units[unit]
        if own.powerHeight > own.height - 8 then own.powerHeight = math.max(0, own.height - 8) end
        refresh()
    end
    local function frameSetting(setting)
        setting.key = prefix .. setting.key
        setting.hidden = hidden
        setting.apply, setting.safe = applyFrame, true
        return add(setting)
    end
    add({ type = "header", label = info.label .. " frame", hidden = hidden })
    frameSetting({ type = "select", key = "display", label = "Frame type", choices = frames.displays,
        description = "AuroUI's frame, Blizzard's, both, or none." })
    frameSetting({ type = "range", key = "width", label = "Width", min = LIMITS.width[1], max = LIMITS.width[2], step = 1 })
    frameSetting({ type = "range", key = "height", label = "Height", min = LIMITS.height[1], max = LIMITS.height[2], step = 1 })
    frameSetting({ type = "select", key = "healthFormat", label = "Health text", choices = UnitFrame.formats })
    frameSetting({ type = "select", key = "healthColor", label = "Health color", choices = UnitFrame.healthColors })
    frameSetting({ type = "text", key = "healthCustom", label = "Custom health text", maxLetters = 60, advanced = true,
        description = "Used when Health text is Custom. Tags: " .. UnitFrame.CUSTOM_TAGS .. ", e.g. [cur] ([perc]%).",
        disabled = format(false), disabledReason = "Set Health text to Custom first." })
    frameSetting({ type = "select", key = "powerFormat", label = "Power text", choices = UnitFrame.formats, advanced = true,
        description = "Shown on power bars 8 or more high." })
    frameSetting({ type = "text", key = "powerCustom", label = "Custom power text", maxLetters = 60, advanced = true,
        description = "Used when Power text is Custom. Tags: " .. UnitFrame.CUSTOM_TAGS .. ".",
        disabled = format(true), disabledReason = "Set Power text to Custom first." })
    frameSetting({ type = "select", key = "numberStyle", label = "Numbers", choices = UnitFrame.numberStyles, advanced = true })
    frameSetting({ type = "select", key = "healthBackground", label = "Missing health color",
        choices = UnitFrame.healthBackgrounds, advanced = true,
        description = "The empty part of the health bar. Dark health color uses the unit's color instead." })
    frameSetting({ type = "range", key = "powerHeight", label = "Power bar height", min = 0, max = 30, step = 1,
        advanced = true, description = "0 hides the power bar. The health bar keeps at least 8." })
    frameSetting({ type = "range", key = "textSize", label = "Text size", min = 8, max = 18, step = 1, advanced = true })
    frameSetting({ type = "range", key = "nameLength", label = "Name length", min = 0, max = 40, step = 1,
        advanced = true, description = "Letters of the name to show; 0 shows the whole name.",
        format = function(value) return value == 0 and "Whole name" or tostring(value) end })
    frameSetting({ type = "select", key = "tooltip", label = "Tooltip", choices = UnitFrame.tooltipModes, advanced = true })
end

handle = engine:RegisterModule(addonName, {
    minApi = 3,
    secure = true,
    version = 3,
    enabledByDefault = false,
    -- The page ends with Appearance: follow the suite or use a custom look.
    appearance = true,
    defaults = defaults,
    migrate = function(data, from)
        -- Version 1 kept the on/off flag in AuroFrames' own settings; the
        -- engine keeps it per profile.
        if from < 2 then
            if type(data.enabled) == "boolean" and engine.settings then
                engine.settings.modules[addonName] = data.enabled
            end
            data.enabled = nil
        end
        -- Version 2 was the development preview: 200 x 36 frames at centre
        -- offsets beside Blizzard's. Frames take the Ever layout and sizes;
        -- a hidden preview frame keeps Blizzard's; health text off stays off.
        if from < 3 then
            for _, info in ipairs(frames.units) do
                local unit = info.unit
                data.positions[unit] = copy(info.position)
                local saved = data.units[unit]
                saved.display = saved.enabled == false and "blizzard" or "ever"
                saved.enabled = nil
                saved.width, saved.height = info.width, info.height
                if data.showHealthText == false then saved.healthFormat = "none" end
            end
            data.showHealthText = nil
        end
    end,
    category = "Frames",
    command = "frames",
    description = "Unit frames: player, target, focus, pet, and the targets of target and focus.",
    settings = settings,
    controls = {
        { label = function() return engine:IsModuleEnabled(addonName) and "Disable" or "Enable" end,
          action = function() onCommand(engine:IsModuleEnabled(addonName) and "disable" or "enable") end },
        { label = function() return engine.Layout:IsUnlocked() and "Lock" or "Move" end,
          action = function() onCommand(engine.Layout:IsUnlocked() and "lock" or "unlock") end },
    },
    setup = function(saved)
        repair(saved)
        db = saved
        frames.db, frames.handle = saved, handle
        for _, info in ipairs(frames.units) do
            local unit = info.unit
            engine.Layout:Register(addonName, unit, {
                label = info.label,
                default = copy(info.position),
                get = function() return db.positions[unit] end,
                size = function() return db.units[unit].width, db.units[unit].height end,
                isActive = function() return handle:IsEnabled() and frames:ShowsOwn(db.units[unit].display) end,
                apply = function() frames:ApplyPositions(db) end,
            })
        end
    end,
    onEnable = function() apply(true) end,
    onDisable = function() apply(false) end,
    -- A new profile is active: frames, positions and sizes follow it. The
    -- engine turns the module on or off afterwards to match the profile.
    onProfile = function(saved)
        repair(saved)
        db = saved
        frames.db = saved
        if handle:IsEnabled() then engine:WhenSafe(addonName .. ":profile", function() apply() end) end
    end,
    onCommand = onCommand,
})


-- AuroFrames: settings, migrations and module registration (/auro frames).
local addonName, frames = ...
local engine = AuroEngine
local UnitFrame = engine.UnitFrame
local db, handle

local LIMITS = {
    width = { 60, 400 }, height = { 16, 120 }, powerHeight = { 0, 30 }, textSize = { 8, 18 }, nameLength = { 0, 40 },
    buffCount = { 0, 40 }, debuffCount = { 0, 40 }, auraSize = { 8, 32 },
}
local CHOICES = {
    display = frames.displays, healthFormat = UnitFrame.formats, powerFormat = UnitFrame.formats,
    numberStyle = UnitFrame.numberStyles, healthColor = UnitFrame.healthColors,
    healthBackground = UnitFrame.healthBackgrounds, tooltip = UnitFrame.tooltipModes,
}

-- Module-wide numbers: path -> { min, max }.
local EXTRA_LIMITS = { castHeight = { 10, 28 }, ["castBar.width"] = { 100, 600 }, ["castBar.height"] = { 10, 40 },
    ["playerAuras.width"] = { 80, 400 }, ["playerAuras.height"] = { 20, 300 }, ["playerAuras.perRow"] = { 3, 20 },
    ["classResources.height"] = { 4, 20 }, ["classResources.totemSize"] = { 14, 40 } }
local EXTRA_CHOICES = { ["castBar.display"] = frames.displays, ["mirror.display"] = frames.displays,
    ["playerAuras.display"] = frames.displays, ["playerAuras.growth"] = frames.auraGrowths,
    ["playerAuras.sort"] = engine.Auras.sorts }
local EXTRA_TOGGLES = { "showCastBars", "castBar.showIcon", "castBar.showTime", "playerAuras.showTime",
    "classResources.enabled", "classResources.druidMana", "classResources.totems" }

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
        -- M5b details, as EverFrames' solo defaults: portraits, combat feedback
        -- and prediction everywhere; level, leader and PvP on the three main
        -- frames; the player's raid group; quest bosses on target and focus.
        showPortrait = true, showCombatFeedback = true, showPrediction = true,
        predictIncoming = true, predictAbsorbs = true, predictHealAbsorbs = true, predictMaxLoss = true,
        showLevel = info.main, showLeader = info.main, showPvP = info.main,
        showGroup = info.unit == "player", showQuestBoss = info.unit == "target" or info.unit == "focus",
        showThreat = false, showRole = false, showRoleIcon = false, showStateIcons = false,
        showCombatIcons = info.unit == "player", showHappiness = info.unit == "pet",
        highlightAggro = false, highlightMouseover = false,
        -- M5d auras, EverSuit's counts: 3 and 3 on the player and the small
        -- frames, 8 buffs and 12 debuffs on the target (only yours) and
        -- focus; 18 icons on the main frames, 12 on the small ones. The
        -- debuff type border is on everywhere, for every debuff.
        buffCount = info.main and info.unit ~= "player" and 8 or 3,
        debuffCount = info.main and info.unit ~= "player" and 12 or 3,
        auraSize = info.main and 18 or 12,
        onlyMyBuffs = false, onlyMyDebuffs = info.unit == "target",
        auraTime = false, auraStacks = true, auraSweep = true,
        dispelHighlight = true, dispelOnlyMine = false,
    }
end
-- The room each following frame was last given for aura rows (Frame.lua).
local auraShift = {}
for _, info in ipairs(frames.units) do
    if info.follow then auraShift[info.unit] = 0 end
end

-- Positions of the cast bars, timers and aura boxes, by layout key.
local extraPositions = {}
for key, position in pairs(frames.castPositions) do extraPositions[key] = position end
for key, position in pairs(frames.auraPositions) do extraPositions[key] = position end
for key, position in pairs(extraPositions) do positions[key] = copy(position) end

local defaults = {
    textStyle = "blizzard", showValues = true, showRaidTarget = true,
    -- M5c: cast bars on the target and focus frames, the standalone player
    -- bar (EverSuit's 220 x 18) and the breath and fatigue timers.
    showCastBars = true, castHeight = 16,
    castBar = { display = "ever", width = 220, height = 18, showIcon = true, showTime = true },
    mirror = { display = "ever" },
    -- M5d: the player buff and debuff boxes (EverSuit's 222 x 62, 6 a row).
    playerAuras = { display = "ever", width = 222, height = 62, perRow = 6, growth = "left", sort = "time",
        showTime = true },
    -- M5d: class resources above the player frame (EverSuit's 8-high strip).
    classResources = { enabled = true, height = 8, druidMana = true, totems = true, totemSize = 22 },
    fader = { enabled = false, alpha = 30, focus = false },
    positions = positions, units = unitDefaults, auraShift = auraShift,
}

-- Reads and writes a dotted path ("castBar.width") in a settings table.
local function at(settings, path)
    local parent, key = settings, path
    local dot = path:find(".", 1, true)
    if dot then parent, key = settings[path:sub(1, dot - 1)], path:sub(dot + 1) end
    return parent, key
end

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
        for key, value in pairs(stock) do
            if type(value) == "boolean" and type(saved[key]) ~= "boolean" then
                saved[key] = value
                fixed[#fixed + 1] = unit .. "." .. key
            end
        end
        if not engine.Layout:IsValidPosition(settings.positions[unit]) then
            settings.positions[unit] = copy(info.position)
            fixed[#fixed + 1] = unit .. ".position"
        end
    end
    for path, range in pairs(EXTRA_LIMITS) do
        local parent, key = at(settings, path)
        local value = parent[key]
        if type(value) ~= "number" or value % 1 ~= 0 or value < range[1] or value > range[2] then
            local stockParent = at(defaults, path)
            parent[key] = stockParent[key]
            fixed[#fixed + 1] = path
        end
    end
    for path, choices in pairs(EXTRA_CHOICES) do
        local parent, key = at(settings, path)
        if not listed(choices, parent[key]) then
            local stockParent = at(defaults, path)
            parent[key] = stockParent[key]
            fixed[#fixed + 1] = path
        end
    end
    for _, path in ipairs(EXTRA_TOGGLES) do
        local parent, key = at(settings, path)
        if type(parent[key]) ~= "boolean" then
            local stockParent = at(defaults, path)
            parent[key] = stockParent[key]
            fixed[#fixed + 1] = path
        end
    end
    for key, position in pairs(extraPositions) do
        if not engine.Layout:IsValidPosition(settings.positions[key]) then
            settings.positions[key] = copy(position)
            fixed[#fixed + 1] = key .. ".position"
        end
    end
    for unit in pairs(auraShift) do
        local value = settings.auraShift[unit]
        if type(value) ~= "number" or value < 0 or value > 2000 then
            settings.auraShift[unit] = 0
            fixed[#fixed + 1] = "auraShift." .. unit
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
    frames:ApplyCasts(db, shown)
    frames:ApplyPlayerAuras(db, shown)
    frames:ApplyClassResources(db, shown)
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
    { type = "button", label = "Reset positions", confirm = true,
      description = "Return AuroFrames' frames to their default positions. Move them from the Layout page or /auro unlock.",
      action = resetPositions },
    { type = "header", label = "Cast bars" },
    { type = "toggle", key = "showCastBars", label = "Cast bars on the target and focus",
      description = "Casts and channels above the target and focus frames.", apply = refresh, safe = true },
    { type = "range", key = "castHeight", label = "Their height", min = EXTRA_LIMITS.castHeight[1],
      max = EXTRA_LIMITS.castHeight[2], step = 1, advanced = true, apply = refresh, safe = true,
      disabled = function() return not db.showCastBars end, disabledReason = "Turn on the cast bars first." },
    { type = "select", key = "castBar.display", label = "Player cast bar", choices = frames.displays,
      description = "AuroUI's bar above the action bars, Blizzard's, both, or none. Move it from the Layout page.",
      apply = refresh, safe = true },
    { type = "range", key = "castBar.width", label = "Player cast bar width", min = EXTRA_LIMITS["castBar.width"][1],
      max = EXTRA_LIMITS["castBar.width"][2], step = 1, advanced = true, apply = refresh, safe = true,
      disabled = function() return not frames:ShowsOwn(db.castBar.display) end,
      disabledReason = "Choose AuroUI or Both for the player cast bar first." },
    { type = "range", key = "castBar.height", label = "Player cast bar height", min = EXTRA_LIMITS["castBar.height"][1],
      max = EXTRA_LIMITS["castBar.height"][2], step = 1, advanced = true, apply = refresh, safe = true,
      disabled = function() return not frames:ShowsOwn(db.castBar.display) end,
      disabledReason = "Choose AuroUI or Both for the player cast bar first." },
    { type = "toggle", key = "castBar.showIcon", label = "Player cast bar spell icon", advanced = true,
      apply = refresh, safe = true, disabled = function() return not frames:ShowsOwn(db.castBar.display) end,
      disabledReason = "Choose AuroUI or Both for the player cast bar first." },
    { type = "toggle", key = "castBar.showTime", label = "Player cast bar time left", advanced = true,
      apply = refresh, safe = true, disabled = function() return not frames:ShowsOwn(db.castBar.display) end,
      disabledReason = "Choose AuroUI or Both for the player cast bar first." },
    { type = "select", key = "mirror.display", label = "Breath and fatigue timers", choices = frames.displays,
      description = "Breath, fatigue and feign death bars: AuroUI's, Blizzard's, both, or none.",
      apply = refresh, safe = true },
    { type = "header", label = "Player buffs and debuffs" },
    { type = "select", key = "playerAuras.display", label = "Buffs and debuffs", choices = frames.displays,
      description = "AuroUI's two boxes left of the minimap, Blizzard's buff frame, both, or none. "
          .. "Right-click a buff to cancel it. Move the boxes from the Layout page.",
      apply = refresh, safe = true },
    { type = "range", key = "playerAuras.perRow", label = "Icons per row", min = EXTRA_LIMITS["playerAuras.perRow"][1],
      max = EXTRA_LIMITS["playerAuras.perRow"][2], step = 1, apply = refresh, safe = true,
      description = "Icons grow to fill the box width.",
      disabled = function() return not frames:ShowsOwn(db.playerAuras.display) end,
      disabledReason = "Choose AuroUI or Both for buffs and debuffs first." },
    { type = "select", key = "playerAuras.sort", label = "Sort by", choices = engine.Auras.sorts,
      apply = refresh, safe = true, disabled = function() return not frames:ShowsOwn(db.playerAuras.display) end,
      disabledReason = "Choose AuroUI or Both for buffs and debuffs first." },
    { type = "select", key = "playerAuras.growth", label = "Grow toward", choices = frames.auraGrowths,
      advanced = true, apply = refresh, safe = true,
      disabled = function() return not frames:ShowsOwn(db.playerAuras.display) end,
      disabledReason = "Choose AuroUI or Both for buffs and debuffs first." },
    { type = "range", key = "playerAuras.width", label = "Box width", min = EXTRA_LIMITS["playerAuras.width"][1],
      max = EXTRA_LIMITS["playerAuras.width"][2], step = 1, advanced = true, apply = refresh, safe = true,
      disabled = function() return not frames:ShowsOwn(db.playerAuras.display) end,
      disabledReason = "Choose AuroUI or Both for buffs and debuffs first." },
    { type = "range", key = "playerAuras.height", label = "Box height", min = EXTRA_LIMITS["playerAuras.height"][1],
      max = EXTRA_LIMITS["playerAuras.height"][2], step = 1, advanced = true, apply = refresh, safe = true,
      description = "The box the mover shows. Many auras flow on below it.",
      disabled = function() return not frames:ShowsOwn(db.playerAuras.display) end,
      disabledReason = "Choose AuroUI or Both for buffs and debuffs first." },
    { type = "toggle", key = "playerAuras.showTime", label = "Time left on each icon", advanced = true,
      apply = refresh, safe = true, disabled = function() return not frames:ShowsOwn(db.playerAuras.display) end,
      disabledReason = "Choose AuroUI or Both for buffs and debuffs first." },
    { type = "header", label = "Class resources" },
    { type = "toggle", key = "classResources.enabled", label = "Class resources",
      description = "Combo points, holy power, a druid's mana while shapeshifted and a shaman's totems, above "
          .. "AuroUI's player frame. Blizzard's show with Blizzard's player frame.",
      apply = refresh, safe = true,
      disabled = function() return not frames:ShowsOwn(db.units.player.display) end,
      disabledReason = "Choose AuroUI or Both for the player frame first." },
    { type = "toggle", key = "classResources.druidMana", label = "Druid mana while shapeshifted",
      description = "A thin mana bar while in bear, cat or travel form.", apply = refresh, safe = true,
      disabled = function() return not db.classResources.enabled end, disabledReason = "Turn on Class resources first." },
    { type = "toggle", key = "classResources.totems", label = "Shaman totem timers",
      description = "Each totem with its time left. Right-click one to destroy it.", apply = refresh, safe = true,
      disabled = function() return not db.classResources.enabled end, disabledReason = "Turn on Class resources first." },
    { type = "range", key = "classResources.height", label = "Combo point and holy power height",
      min = EXTRA_LIMITS["classResources.height"][1], max = EXTRA_LIMITS["classResources.height"][2], step = 1,
      advanced = true, apply = refresh, safe = true,
      disabled = function() return not db.classResources.enabled end, disabledReason = "Turn on Class resources first." },
    { type = "range", key = "classResources.totemSize", label = "Totem icon size",
      min = EXTRA_LIMITS["classResources.totemSize"][1], max = EXTRA_LIMITS["classResources.totemSize"][2], step = 1,
      advanced = true, apply = refresh, safe = true,
      disabled = function() return not (db.classResources.enabled and db.classResources.totems) end,
      disabledReason = "Turn on Shaman totem timers first." },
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
    frameSetting({ type = "toggle", key = "showPortrait", label = "Portrait",
        description = "The unit's face beside the bars, as on Blizzard's frames." })
    frameSetting({ type = "toggle", key = "showPrediction", label = "Health prediction",
        description = "Incoming heals, absorbs, heal absorbs and lost maximum health over the health bar." })
    -- Auras (M5d): counts, size and only yours at the top; the rest advanced.
    local function noAuras()
        return db.units[unit].buffCount + db.units[unit].debuffCount == 0
    end
    frameSetting({ type = "range", key = "buffCount", label = "Buff icons", min = 0, max = LIMITS.buffCount[2], step = 1,
        description = "Buffs under the frame, below its detail row. 0 shows none. Frames below move to make room." })
    frameSetting({ type = "range", key = "debuffCount", label = "Debuff icons", min = 0, max = LIMITS.debuffCount[2],
        step = 1, description = "Debuffs after the buffs. 0 shows none." })
    frameSetting({ type = "range", key = "auraSize", label = "Aura icon size", min = LIMITS.auraSize[1],
        max = LIMITS.auraSize[2], step = 1, disabled = noAuras, disabledReason = "Show some buff or debuff icons first." })
    frameSetting({ type = "toggle", key = "onlyMyDebuffs", label = "Only my debuffs",
        description = "Debuffs you applied, as on Blizzard's target frame.",
        disabled = function() return db.units[unit].debuffCount == 0 end,
        disabledReason = "Show some debuff icons first." })
    frameSetting({ type = "toggle", key = "onlyMyBuffs", label = "Only my buffs", advanced = true,
        description = "Buffs you cast, such as your heals over time.",
        disabled = function() return db.units[unit].buffCount == 0 end, disabledReason = "Show some buff icons first." })
    frameSetting({ type = "toggle", key = "auraTime", label = "Aura time text", advanced = true,
        disabled = noAuras, disabledReason = "Show some buff or debuff icons first." })
    frameSetting({ type = "toggle", key = "auraStacks", label = "Aura stack counts", advanced = true,
        disabled = noAuras, disabledReason = "Show some buff or debuff icons first." })
    frameSetting({ type = "toggle", key = "auraSweep", label = "Aura timer sweep", advanced = true,
        description = "The icon darkens as the aura runs out.",
        disabled = noAuras, disabledReason = "Show some buff or debuff icons first." })
    frameSetting({ type = "toggle", key = "dispelHighlight", label = "Debuff type border", advanced = true,
        description = "A border in the debuff's type color (magic, curse, disease, poison) on friendly units, "
            .. "in combat too." })
    frameSetting({ type = "toggle", key = "dispelOnlyMine", label = "Only debuffs you can dispel", advanced = true,
        disabled = function() return not db.units[unit].dispelHighlight end,
        disabledReason = "Turn on Debuff type border first." })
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
    -- Details (advanced): the row under the frame, icons, highlights, prediction parts.
    local function off(key) return function() return not db.units[unit][key] end end
    local function detail(key, label, description, applies, needs)
        if applies == false then return end
        frameSetting({ type = "toggle", key = key, label = label, description = description, advanced = true,
            disabled = needs and off(needs[1]), disabledReason = needs and needs[2] })
    end
    local portrait = { "showPortrait", "Turn on Portrait first." }
    local prediction = { "showPrediction", "Turn on Health prediction first." }
    detail("showCombatFeedback", "Combat feedback on the portrait", "Damage and healing numbers for a moment.",
        nil, portrait)
    detail("showLevel", "Level", "Under the frame, colored by difficulty, with Elite or Rare.")
    detail("showLeader", "Leader and assist", "Leader, Assist or Looter under the frame.")
    detail("showGroup", "Raid group", "Group 1 to 8 under the frame in a raid.", unit == "player")
    detail("showQuestBoss", "Quest boss", "Quest under the frame for a quest boss.", unit ~= "player" and unit ~= "pet")
    detail("showPvP", "PvP", "PvP or FFA under the frame; yours counts down when it is ending.")
    detail("showThreat", "Threat", "Your share of an enemy's threat, or a friend's aggro.")
    detail("showRole", "Role", "Tank, Healer or Damage, and main tank or assist, under the frame.")
    detail("showRoleIcon", "Role icon", "The group role as an icon on the top edge.")
    detail("showStateIcons", "Ready check, summon and phase icons",
        "Ready check, summon, resurrection and other-phase icons on the top edge.")
    detail("showCombatIcons", "Combat and resting icons", "Crossed swords in combat, a moon while resting.",
        unit == "player")
    detail("showHappiness", "Pet happiness", "A hunter pet's happiness on the top edge.", unit == "pet")
    detail("highlightAggro", "Aggro border", "A red border while the unit has aggro.")
    detail("highlightMouseover", "Mouseover highlight", "Lighten the health bar while the pointer is over it.")
    detail("predictIncoming", "Incoming heals", nil, nil, prediction)
    detail("predictAbsorbs", "Damage absorbs", "A strip along the top of the health bar.", nil, prediction)
    detail("predictHealAbsorbs", "Heal absorbs", nil, nil, prediction)
    detail("predictMaxLoss", "Lost maximum health", "The health bar narrows; the lost part shows dark red.",
        nil, prediction)
end

handle = engine:RegisterModule(addonName, {
    minApi = 3,
    secure = true,
    version = 4,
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
        -- Version 4 adds the detail row under the frames: the pet and the
        -- target of target move below it unless they were moved.
        if from < 4 then
            for _, info in ipairs(frames.units) do
                local saved = data.positions[info.unit]
                if (info.unit == "pet" or info.unit == "targettarget") and saved.point == info.position.point
                    and saved.x == info.position.x and saved.y == 0 then
                    saved.y = info.position.y
                end
            end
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
        engine.Layout:Register(addonName, "castbar", {
            label = "Player cast bar",
            default = copy(frames.castPositions.castbar),
            get = function() return db.positions.castbar end,
            size = function() return db.castBar.width, db.castBar.height end,
            isActive = function() return handle:IsEnabled() and frames:StandaloneShown(db) end,
            apply = function() frames:PlaceCasts(db) end,
        })
        for _, box in ipairs({ { "buffs", "Player buffs" }, { "debuffs", "Player debuffs" } }) do
            local key = box[1]
            engine.Layout:Register(addonName, key, {
                label = box[2],
                default = copy(frames.auraPositions[key]),
                get = function() return db.positions[key] end,
                size = function() return db.playerAuras.width, db.playerAuras.height end,
                isActive = function() return handle:IsEnabled() and frames:PlayerAurasShown(db) end,
                apply = function() frames:PlacePlayerAuras(db) end,
            })
        end
        engine.Layout:Register(addonName, "mirror", {
            label = "Breath and fatigue timers",
            default = copy(frames.castPositions.mirror),
            get = function() return db.positions.mirror end,
            size = function()
                return frames.MIRROR_WIDTH, 3 * frames.MIRROR_HEIGHT + 2 * frames.MIRROR_GAP
            end,
            isActive = function() return handle:IsEnabled() and frames:MirrorShown(db) end,
            apply = function() frames:PlaceCasts(db) end,
        })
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


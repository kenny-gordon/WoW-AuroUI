-- AuroFrames: settings, migrations and module registration (/auro frames).
local addonName, frames = ...
local engine = AuroEngine
local UnitFrame = engine.UnitFrame
local db, handle

local LIMITS = {
    width = { 60, 400 }, height = { 16, 120 }, powerHeight = { 0, 30 }, textSize = { 8, 18 }, nameLength = { 0, 40 },
    buffCount = { 0, 40 }, debuffCount = { 0, 40 }, auraSize = { 8, 32 }, minTextSize = { 6, 18 },
}
local CHOICES = {
    display = frames.displays, healthFormat = UnitFrame.formats, powerFormat = UnitFrame.formats,
    numberStyle = UnitFrame.numberStyles, healthColor = UnitFrame.healthColors,
    healthBackground = UnitFrame.healthBackgrounds, tooltip = UnitFrame.tooltipModes,
}
-- The group grids (M5e) check these too.
local GROUP_LIMITS = { spacing = { 0, 30 }, privateAuras = { 0, 4 }, privateAuraSize = { 10, 32 }, rangeAlpha = { 0, 100 },
    dockGap = { 0, 40 } }
local GROUP_CHOICES = { auraPlacement = frames.auraPlacements, powerFilter = UnitFrame.powerFilters }
for key, range in pairs(LIMITS) do GROUP_LIMITS[key] = range end
for key, list in pairs(CHOICES) do GROUP_CHOICES[key] = list end

-- The solo frames, then the group grids: the settings both share.
local everyFrame = {}
for _, info in ipairs(frames.units) do everyFrame[#everyFrame + 1] = info end
for _, info in ipairs(frames.groups) do everyFrame[#everyFrame + 1] = info end

-- Module-wide numbers: path -> { min, max }.
local EXTRA_LIMITS = { castHeight = { 10, 28 }, ["castBar.width"] = { 100, 600 }, ["castBar.height"] = { 10, 40 },
    ["playerAuras.width"] = { 80, 400 }, ["playerAuras.height"] = { 20, 300 }, ["playerAuras.perRow"] = { 3, 20 },
    ["classResources.height"] = { 4, 20 }, ["classResources.totemSize"] = { 14, 40 },
    ["raidTools.size"] = { 16, 36 }, ["raidTools.pull"] = { 3, 30 } }
local EXTRA_CHOICES = { ["castBar.display"] = frames.displays, ["mirror.display"] = frames.displays,
    ["playerAuras.display"] = frames.displays, ["playerAuras.growth"] = frames.auraGrowths,
    ["playerAuras.sort"] = engine.Auras.sorts, ["raidTools.show"] = frames.raidToolsShows,
    ["raidTools.style"] = frames.raidToolsStyles,
    ["classResources.position"] = frames.classResourcePositions }
local EXTRA_TOGGLES = { "showCastBars", "castBar.showIcon", "castBar.showTime", "playerAuras.showTime",
    "playerAuras.followMinimap",
    "classResources.enabled", "classResources.druidMana", "classResources.totems",
    "raidTools.enabled", "raidTools.panel", "raidTools.fade", "raidTools.autoClose", "raidTools.hideBlizzard",
    "raidTools.world", "raidTools.checks", "raidTools.group", "raidTools.leave", "fader.groups",
    "customColors" }

local function copy(position)
    return { point = position.point, relPoint = position.relPoint, x = position.x, y = position.y,
        stack = position.stack }
end

-- A layout entry's defaults: the Aurochs spot and Blizzard's Classic and Modern ones.
local function layoutDefaults(key, position)
    return {
        aurochs = copy(position),
        classic = copy(frames.layouts.classic[key]),
        modern = copy(frames.layouts.modern[key]),
    }
end

local positions, unitDefaults = {}, {}
for _, info in ipairs(everyFrame) do
    positions[info.unit] = copy(info.position)
    unitDefaults[info.unit] = {
        display = "auro", width = info.width, height = info.height, powerHeight = info.powerHeight,
        -- Health numbers always on the solo frames (and the party, Groups.lua);
        -- compact raid and boss cells show only what is missing.
        textSize = info.textSize or 11, healthFormat = info.group and "missing" or "currentMax",
        powerFormat = "none", numberStyle = "short",
        healthCustom = "[cur] / [max]", powerCustom = "[cur]", healthColor = "class",
        healthBackground = "auto", nameLength = 0, tooltip = "always",
        -- M5b details, the solo defaults: combat feedback and
        -- prediction everywhere; portraits, level, leader and PvP on the three
        -- main frames (the small ones keep their width for the name); the
        -- player's raid group; quest bosses on target and focus.
        showPortrait = info.main == true, showCombatFeedback = true, showPrediction = true,
        predictIncoming = true, predictAbsorbs = true, predictHealAbsorbs = true, predictMaxLoss = true,
        -- FRM-15b: estimates from spell text; your heals over time show as
        -- incoming healing everywhere but bosses, damage over time is off.
        estimateHots = info.kind ~= "boss", estimateDots = false,
        showLevel = info.main, showLeader = info.main, showPvP = info.main,
        showGroup = info.unit == "player", showQuestBoss = info.unit == "target" or info.unit == "focus",
        showThreat = false, showRole = false, showRoleIcon = false, showStateIcons = false,
        showCombatIcons = info.unit == "player", showHappiness = info.unit == "pet",
        highlightAggro = false, highlightMouseover = false,
        -- M5d auras, counts: 3 and 3 on the player and the small
        -- frames, 8 buffs and 12 debuffs on the target (only yours) and
        -- focus; 18 icons on the main frames, 12 on the small ones. The
        -- debuff type border is on everywhere, for every debuff.
        buffCount = info.main and info.unit ~= "player" and 8 or 3,
        debuffCount = info.main and info.unit ~= "player" and 12 or 3,
        auraSize = info.main and 18 or 12,
        onlyMyBuffs = false, onlyMyDebuffs = info.unit == "target",
        auraTime = false, auraStacks = true, auraSweep = true,
        dispelHighlight = true, dispelOnlyMine = false,
        -- M5e: text fitted to the health bar, never below 10.
        fitText = true, minTextSize = 10,
        -- Name and health on two lines where the health bar has room: the
        -- solo frames (raid cells keep one line; the party has its own below).
        twoLineText = not info.group,
    }
    -- M5e group cells: no portrait; role, ready check and
    -- summon icons; aggro, target and mouseover borders; the debuffs you can
    -- dispel; private auras; members out of range at 45 %; tooltips out of
    -- combat, so they stay clear while healing. Then each grid's own
    -- (Groups.lua: auras, sorting, power).
    if info.group then
        local cell = unitDefaults[info.unit]
        cell.showPortrait, cell.showCombatFeedback, cell.showLevel, cell.showLeader = false, false, false, false
        cell.showPvP, cell.showRoleIcon, cell.showStateIcons = false, true, true
        cell.highlightAggro, cell.highlightMouseover, cell.highlightTarget = true, true, true
        cell.dispelOnlyMine = true
        cell.privateAuras, cell.privateAuraSize = 2, 18
        cell.tooltip, cell.spacing, cell.rangeAlpha = "notCombat", 2, 45
        -- The debuff type badge, a raid-frame indicator (off).
        if info.kind ~= "boss" then cell.dispelBadge = false end
        for key, value in pairs(info.cell) do cell[key] = value end
    end
end

-- Positions of the cast bars, timers and aura boxes, by layout key.
local extraPositions = {}
for key, position in pairs(frames.castPositions) do extraPositions[key] = position end
for key, position in pairs(frames.auraPositions) do extraPositions[key] = position end
extraPositions.raidTools = frames.raidToolsPosition
for key, position in pairs(extraPositions) do positions[key] = copy(position) end

local defaults = {
    textStyle = "blizzard", showValues = true, showRaidTarget = true,
    -- M5c: cast bars on the target and focus frames, the standalone player
    -- bar (220 x 18) and the breath and fatigue timers.
    showCastBars = true, castHeight = 16,
    castBar = { display = "auro", width = 220, height = 18, showIcon = true, showTime = true },
    mirror = { display = "auro" },
    -- M5d: the player buff and debuff boxes (222 x 94: three rows of seven
    -- 30-pixel icons, so three rows of buffs fit above the debuffs).
    playerAuras = { display = "auro", width = 222, height = 94, perRow = 7, growth = "left", sort = "time",
        showTime = true, followMinimap = true },
    -- M5d: class resources above the player frame (an 8-high strip).
    classResources = { enabled = true, height = 8, druidMana = true, totems = true, totemSize = 22,
        position = "above" },
    fader = { enabled = false, alpha = 30, focus = false, groups = false },
    -- M5f: the raid tools tab and drawer in place of Blizzard's raid manager
    -- (shown in a group, a block, markers 22, a 10-second pull, every part).
    raidTools = { enabled = true, show = "group", style = "block", size = 22, pull = 10, panel = true, fade = false,
        autoClose = true, hideBlizzard = true, world = true, checks = true, group = true, leave = true },
    -- ENG-90: the player's own reaction and power colors, off by default (Blizzard's).
    customColors = false, unitColors = {},
    positions = positions, units = unitDefaults,
}
for _, entry in ipairs(UnitFrame.CUSTOM_COLORS) do
    defaults.unitColors[entry.key] = { entry.color[1], entry.color[2], entry.color[3] }
end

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
    for _, info in ipairs(everyFrame) do
        local unit, saved, stock = info.unit, settings.units[info.unit], unitDefaults[info.unit]
        local limits, choices = LIMITS, CHOICES
        if info.group then limits, choices = GROUP_LIMITS, GROUP_CHOICES end
        for key, range in pairs(limits) do
            local value = saved[key]
            if stock[key] ~= nil and (type(value) ~= "number" or value % 1 ~= 0 or value < range[1] or value > range[2]) then
                saved[key] = stock[key]
                fixed[#fixed + 1] = unit .. "." .. key
            end
        end
        -- Each grid's own lists.
        for key, list in pairs(info.choices or {}) do
            if not choices[key] and not listed(list, saved[key]) then
                saved[key] = stock[key]
                fixed[#fixed + 1] = unit .. "." .. key
            end
        end
        if saved.powerHeight > saved.height - 8 then
            saved.powerHeight = math.min(stock.powerHeight, saved.height - 8)
            fixed[#fixed + 1] = unit .. ".powerHeight"
        end
        for key, list in pairs(choices) do
            list = info.choices and info.choices[key] or list
            if stock[key] ~= nil and not listed(list, saved[key]) then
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
    if not listed(UnitFrame.textStyles, settings.textStyle) then
        settings.textStyle = defaults.textStyle
        fixed[#fixed + 1] = "textStyle"
    end
    local fader = settings.fader
    if type(fader.alpha) ~= "number" or fader.alpha < 0 or fader.alpha > 100 then
        fader.alpha = defaults.fader.alpha
        fixed[#fixed + 1] = "fader.alpha"
    end
    if type(settings.unitColors) ~= "table" then settings.unitColors = {} end
    for key, stock in pairs(defaults.unitColors) do
        if not engine.Appearance.IsColor(settings.unitColors[key]) then
            settings.unitColors[key] = { stock[1], stock[2], stock[3] }
            fixed[#fixed + 1] = "unitColors." .. key
        end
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
    UnitFrame:SetCustomColors(shown and db.customColors and db.unitColors or nil)
    frames:Apply(db, shown)
    frames:ApplyCasts(db, shown)
    frames:ApplyPlayerAuras(db, shown)
    frames:ApplyClassResources(db, shown)
    frames:ApplyGroups(db, shown)
    frames:ApplyRaidTools(db, shown)
    frames:ApplyFader()
    engine.Layout:Refresh()
end

-- Keyed settings call this after saving; the engine defers it past combat.
local function refresh()
    if handle:IsEnabled() then apply(true) else engine.Layout:Refresh() end
end

local function resetPositions()
    if handle:Report(engine.Layout:Reset(addonName)) then print("AuroFrames: positions reset.") end
end

local function onCommand(rest)
    local command = rest:lower()
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
    elseif command == "values" then
        if handle:Report(engine:SetOption(addonName, "showValues", not db.showValues)) then
            print("AuroFrames: " .. (InCombatLockdown() and "change will apply after combat." or "updated."))
        end
    elseif command == "unlock" or command == "lock" then
        if command == "unlock" and not handle:IsEnabled() then
            print("AuroFrames: turn AuroFrames on before moving its frames.")
            return
        end
        handle:Report(engine.Layout:SetUnlocked(command == "unlock"))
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
for _, info in ipairs(everyFrame) do unitChoices[#unitChoices + 1] = { value = info.unit, label = info.label } end

local settings = {
    { type = "header", label = "General" },
    { type = "select", key = "textStyle", label = "Text style", choices = UnitFrame.textStyles,
      description = "Blizzard's font keeps the look of Blizzard's frames. Follow Appearance uses the font, "
          .. "outline and shadow chosen under Appearance.", apply = refresh, safe = true },
    { type = "toggle", key = "showValues", label = "Show health and power text",
      description = "Off hides every frame's numbers; known status (Dead, Offline) still shows.",
      apply = refresh, safe = true },
    { type = "toggle", key = "showRaidTarget", label = "Show raid target markers",
      description = "Show raid target markers beside the frames.", apply = refresh, safe = true },
    { type = "header", label = "Unit frames" },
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

-- ENG-90: the colors, after General (before the frame picker's section).
do
    local colors = {
        { type = "subheader", label = "Colors" },
        { type = "toggle", key = "customColors", label = "Choose my own colors",
          description = "Pick the reaction and power colors below. Off: Blizzard's. Class colors stay Blizzard's.",
          apply = refresh, safe = true },
    }
    local function off() return not db.customColors end
    for _, entry in ipairs(UnitFrame.CUSTOM_COLORS) do
        colors[#colors + 1] = { type = "color", key = "unitColors." .. entry.key, label = entry.label,
            description = entry.key:find("^%u") and ("Power bars that show " .. entry.label:lower() .. ".")
                or ("Health bars of " .. entry.label:lower() .. " units that are not players."),
            disabled = off, disabledReason = "Turn on Choose my own colors first.", apply = refresh, safe = true }
    end
    for i, setting in ipairs(colors) do table.insert(settings, 4 + i, setting) end
end

-- Blizzard's layouts fix a frame's size (Frame.lua's UnitConfig); the
-- player's own size comes back in Aurochs.
local SIZE_REASON = "Blizzard's layouts use Blizzard's frame sizes; pick Aurochs to change this."
local function sizeFixed(unit, key)
    return (key == "width" or key == "height") and frames.blizzardSizes[unit] ~= nil
end

for _, info in ipairs(everyFrame) do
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
        if sizeFixed(unit, setting.key) then
            local own, ownReason = setting.disabled, setting.disabledReason
            local function blizzard() return engine.Layout:IsBlizzard() end
            setting.disabled = function()
                if blizzard() then return true end
                if type(own) == "function" then return own() end
                return own
            end
            setting.disabledReason = function()
                if blizzard() then return SIZE_REASON end
                if type(ownReason) == "function" then return ownReason() end
                return ownReason
            end
        end
        setting.key = prefix .. setting.key
        setting.hidden = hidden
        setting.apply, setting.safe = applyFrame, true
        return add(setting)
    end
    local group = info.group == true
    add({ type = "subheader", label = info.label .. (group and " frames" or " frame"), hidden = hidden })
    frameSetting({ type = "select", key = "display", label = "Frame type", choices = frames.displays,
        description = group and "AuroUI's frames, Blizzard's, both, or none. Another group addon that "
            .. "provides " .. info.label:lower() .. " frames takes them over." or "AuroUI's frame, Blizzard's, both, or none." })
    frameSetting({ type = "range", key = "width", label = "Width", min = LIMITS.width[1], max = LIMITS.width[2], step = 1,
        description = group and "Each member's width." or "The frame's width." })
    frameSetting({ type = "range", key = "height", label = "Height", min = LIMITS.height[1], max = LIMITS.height[2], step = 1,
        description = group and "Each member's height, power bar included." or "The frame's height, power bar included." })
    if group then
        local stock = unitDefaults[unit]
        if stock.growth then
            frameSetting({ type = "select", key = "growth", label = "Grow toward", choices = info.choices.growth,
                description = "The direction each next member goes." })
        end
        if stock.arrangement then
            frameSetting({ type = "select", key = "arrangement", label = "Arrange", choices = info.choices.arrangement,
                description = "Each raid group a column of five, side by side; or each a row, rows stacked down. "
                    .. "Match the layout: columns in Aurochs, rows in Classic and Modern." })
        end
        if stock.previewSize then
            frameSetting({ type = "select", key = "previewSize", label = "Preview size", choices = info.choices.previewSize,
                description = "How many sample members show while frames are unlocked, to place the raid for "
                    .. "10, 20 or 40 players." })
        end
        frameSetting({ type = "range", key = "spacing", label = "Spacing", min = GROUP_LIMITS.spacing[1],
            max = GROUP_LIMITS.spacing[2], step = 1,
            description = "Between members, after any detail and aura rows under each." })
        if stock.sort then
            frameSetting({ type = "select", key = "sort", label = "Sort", choices = info.choices.sort,
                description = "The client sorts the members, in combat too." })
        end
        if stock.align then
            frameSetting({ type = "select", key = "align", label = "Line up", choices = info.choices.align,
                description = "The line keeps room for five; the bosses that are up sit at its start, centre or end, "
                    .. "or spread along it." })
        end
        if stock.showCast ~= nil then
            frameSetting({ type = "toggle", key = "showCast", label = unit == "boss" and "Boss cast bars" or "Cast bars",
                description = "Each one's casts on a bar: above the frame when they sit in a row, to its left "
                    .. "in a column as Blizzard's.",
                disabled = function() return not db.showCastBars end,
                disabledReason = "Turn on Cast bars on the target and focus first." })
        end
        if stock.showPlayer ~= nil then
            frameSetting({ type = "toggle", key = "showPlayer", label = "Include yourself",
                description = "Your own frame among the members." })
            frameSetting({ type = "toggle", key = "showSolo", label = "Show while solo",
                description = "Your own frame in the group grid when you are not in a group." })
        end
        if stock.showPets ~= nil then
            frameSetting({ type = "toggle", key = "showPets", label = "Pets",
                description = info.groups and "Pets in a band after the raid, with name, health and debuffs."
                    or "Pets in a column beside the party, each beside its owner while everyone has one." })
        end
        if stock.dock ~= nil then
            frameSetting({ type = "toggle", key = "dock", label = "Dock above the raid",
                description = "A row above AuroUI's raid frames, moving with them. Off: its own spot, moved from "
                    .. "the Layout page." })
            frameSetting({ type = "range", key = "dockGap", label = "Gap above the raid", min = GROUP_LIMITS.dockGap[1],
                max = GROUP_LIMITS.dockGap[2], step = 1, advanced = true,
                description = "The space between the row and the raid frames.",
                disabled = function() return not db.units[unit].dock end, disabledReason = "Turn on Dock above the raid first." })
        end
        if info.kind ~= "boss" then
            frameSetting({ type = "select", key = "powerFilter", label = "Power bars", choices = UnitFrame.powerFilters,
                description = "Healers only gives everyone else's power strip to the health bar. Without assigned "
                    .. "roles, mana users count as healers." })
            frameSetting({ type = "range", key = "rangeAlpha", label = "Out of range opacity", min = 0, max = 100,
                step = 5, format = function(value) return value .. "%" end,
                description = "Members too far away for your spells fade to this. 100 keeps them as they are." })
        end
    end
    local function subheader(label) add({ type = "subheader", label = info.label .. ": " .. label, hidden = hidden }) end
    subheader("health and power")
    frameSetting({ type = "select", key = "healthFormat", label = "Health text", choices = UnitFrame.formats,
        description = "The numbers on the health bar. Custom uses Custom health text below." })
    frameSetting({ type = "select", key = "healthColor", label = "Health color", choices = UnitFrame.healthColors,
        description = "Class or reaction color; a dark bar whose missing health shows the color; or green to red by health." })
    frameSetting({ type = "toggle", key = "showPortrait", label = "Portrait",
        description = "The unit's face beside the bars, as on Blizzard's frames." })
    frameSetting({ type = "toggle", key = "showPrediction", label = "Health prediction",
        description = "Incoming heals, absorbs, heal absorbs and lost maximum health over the health bar." })
    frameSetting({ type = "select", key = "healthBackground", label = "Missing health color",
        choices = UnitFrame.healthBackgrounds,
        description = "The empty part of the health bar. Dark health color uses the unit's color instead." })
    frameSetting({ type = "range", key = "powerHeight", label = "Power bar height", min = 0, max = 30, step = 1,
        description = "0 hides the power bar. The health bar keeps at least 8." })
    subheader("auras")
    -- Auras (M5d): counts and size first, then the finer choices.
    local function noAuras()
        return db.units[unit].buffCount + db.units[unit].debuffCount == 0
    end
    frameSetting({ type = "range", key = "buffCount", label = "Buff icons", min = 0, max = LIMITS.buffCount[2], step = 1,
        description = "Buffs under the frame, below its detail row. 0 shows none. Frames below move to make room." })
    frameSetting({ type = "range", key = "debuffCount", label = "Debuff icons", min = 0, max = LIMITS.debuffCount[2],
        step = 1, description = "Debuffs after the buffs. 0 shows none." })
    if group then
        frameSetting({ type = "select", key = "auraPlacement", label = "Aura icons", choices = frames.auraPlacements,
            disabled = noAuras, disabledReason = "Show some buff or debuff icons first.",
            description = "Below each frame, or one line inside the health bar (debuffs from the left, buffs "
                .. "from the right) as Blizzard's raid frames." })
        frameSetting({ type = "range", key = "privateAuras", label = "Private auras", min = 0,
            max = GROUP_LIMITS.privateAuras[2], step = 1, advanced = true,
            description = "Boss debuffs only the client may show, drawn by the client in the frame's centre. 0 shows none." })
        frameSetting({ type = "range", key = "privateAuraSize", label = "Private aura size",
            min = GROUP_LIMITS.privateAuraSize[1], max = GROUP_LIMITS.privateAuraSize[2], step = 1, advanced = true,
            description = "The size of the private aura icons.",
            disabled = function() return db.units[unit].privateAuras == 0 end,
            disabledReason = "Show some private auras first." })
    end
    frameSetting({ type = "range", key = "auraSize", label = "Aura icon size", min = LIMITS.auraSize[1],
        max = LIMITS.auraSize[2], step = 1, description = "The size of the buff and debuff icons.", disabled = noAuras, disabledReason = "Show some buff or debuff icons first." })
    frameSetting({ type = "toggle", key = "onlyMyDebuffs", label = "Only my debuffs",
        description = "Debuffs you applied, as on Blizzard's target frame.",
        disabled = function() return db.units[unit].debuffCount == 0 end,
        disabledReason = "Show some debuff icons first." })
    frameSetting({ type = "toggle", key = "onlyMyBuffs", label = "Only my buffs",
        description = "Buffs you cast, such as your heals over time.",
        disabled = function() return db.units[unit].buffCount == 0 end, disabledReason = "Show some buff icons first." })
    frameSetting({ type = "toggle", key = "shortBuffs", label = "Only short buffs",
        description = "Leaves out buffs that last over a minute, such as Fortitude, so heals over time and shields "
            .. "keep their place.",
        disabled = function() return db.units[unit].buffCount == 0 end, disabledReason = "Show some buff icons first." })
    frameSetting({ type = "toggle", key = "auraRefresh", label = "Refresh highlight",
        description = "Your own buffs and debuffs get a thin accent edge once recasting them keeps the time left, "
            .. "as the game times it.",
        disabled = function()
            local cfg = db.units[unit]
            return not ((cfg.onlyMyBuffs and cfg.buffCount > 0) or (cfg.onlyMyDebuffs and cfg.debuffCount > 0))
        end, disabledReason = "Turn on Only my buffs or Only my debuffs first." })
    frameSetting({ type = "toggle", key = "auraTime", label = "Aura time text",
        description = "Time left on each icon.",
        disabled = noAuras, disabledReason = "Show some buff or debuff icons first." })
    frameSetting({ type = "toggle", key = "auraStacks", label = "Aura stack counts",
        description = "The number of stacks on each icon.",
        disabled = noAuras, disabledReason = "Show some buff or debuff icons first." })
    frameSetting({ type = "toggle", key = "auraSweep", label = "Aura timer sweep",
        description = "The icon darkens as the aura runs out.",
        disabled = noAuras, disabledReason = "Show some buff or debuff icons first." })
    frameSetting({ type = "toggle", key = "dispelHighlight", label = "Debuff type border",
        description = "A border in the debuff's type color (magic, curse, disease, poison) on friendly units, "
            .. "in combat too." })
    local stock = unitDefaults[unit]
    if stock.dispelBadge ~= nil then
        frameSetting({ type = "toggle", key = "dispelBadge", label = "Debuff type badge",
            description = "A small square in the debuff's type color at the top right of the health bar, "
                .. "in combat too. It shows the type while the border shows aggro." })
    end
    frameSetting({ type = "toggle", key = "dispelOnlyMine", label = "Only debuffs you can dispel",
        description = "The border and badge show only for debuffs your class can remove.",
        disabled = function() return not (db.units[unit].dispelHighlight or db.units[unit].dispelBadge) end,
        disabledReason = stock.dispelBadge ~= nil and "Turn on Debuff type border or badge first."
            or "Turn on Debuff type border first." })
    subheader("text")
    frameSetting({ type = "text", key = "healthCustom", label = "Custom health text", maxLetters = 60, advanced = true,
        description = "Used when Health text is Custom. Tags: " .. UnitFrame.CUSTOM_TAGS .. ", e.g. [cur] ([perc]%).",
        disabled = format(false), disabledReason = "Set Health text to Custom first." })
    frameSetting({ type = "select", key = "powerFormat", label = "Power text", choices = UnitFrame.formats,
        description = "Shown on power bars 8 or more high." })
    frameSetting({ type = "text", key = "powerCustom", label = "Custom power text", maxLetters = 60, advanced = true,
        description = "Used when Power text is Custom. Tags: " .. UnitFrame.CUSTOM_TAGS .. ".",
        disabled = format(true), disabledReason = "Set Power text to Custom first." })
    frameSetting({ type = "select", key = "numberStyle", label = "Numbers", choices = UnitFrame.numberStyles,
        description = "How large numbers are shortened." })
    frameSetting({ type = "range", key = "textSize", label = "Text size", min = 8, max = 18, step = 1,
        description = "The size of the name and numbers." })
    frameSetting({ type = "toggle", key = "twoLineText", label = "Name and health on two lines",
        description = "The name takes the top line and the health number the bottom one, so long names fit. "
            .. "A health bar too short for two lines keeps one." })
    frameSetting({ type = "toggle", key = "fitText", label = "Fit text to the frame",
        description = "Smaller text on a short health bar; on compact cells with auras inside, the name and "
            .. "health go on the line above them." })
    frameSetting({ type = "range", key = "minTextSize", label = "Smallest text", min = LIMITS.minTextSize[1],
        max = LIMITS.minTextSize[2], step = 1, advanced = true,
        description = "Fitted text never goes below this; a health bar too short for it hides the text.",
        disabled = function() return not db.units[unit].fitText end, disabledReason = "Turn on Fit text to the frame first." })
    frameSetting({ type = "range", key = "nameLength", label = "Name length", min = 0, max = 40, step = 1,
        description = "Letters of the name to show; 0 shows the whole name.",
        format = function(value) return value == 0 and "Whole name" or tostring(value) end })
    subheader("details")
    frameSetting({ type = "select", key = "tooltip", label = "Tooltip", choices = UnitFrame.tooltipModes,
        description = "When hovering the frame shows the unit's tooltip." })
    -- Details: the row under the frame, icons, highlights; the prediction parts are advanced.
    local function off(key) return function() return not db.units[unit][key] end end
    local function detail(key, label, description, applies, needs)
        if applies == false then return end
        frameSetting({ type = "toggle", key = key, label = label, description = description,
            advanced = key:find("^predict") ~= nil or key:find("^estimate") ~= nil,
            disabled = needs and off(needs[1]), disabledReason = needs and needs[2] })
    end
    local portrait = { "showPortrait", "Turn on Portrait first." }
    local prediction = { "showPrediction", "Turn on Health prediction first." }
    detail("showCombatFeedback", "Combat feedback on the portrait", "Damage and healing numbers for a moment.",
        nil, portrait)
    detail("showLevel", "Level", "Under the frame, colored by difficulty, with Elite or Rare.")
    detail("showLeader", "Leader and assist", "Leader, Assist or Looter under the frame.")
    detail("showGroup", "Raid group", "Group 1 to 8 under the frame in a raid.", unit == "player")
    detail("showQuestBoss", "Quest boss", "Quest under the frame for a quest boss.",
        unit ~= "player" and unit ~= "pet" and not group)
    detail("showPvP", "PvP", "PvP or FFA under the frame; yours counts down when it is ending.")
    detail("showThreat", "Threat", "Your share of an enemy's threat, or a friend's aggro.")
    detail("showRole", "Role", "Tank, Healer or Damage, and main tank or assist, under the frame.")
    detail("showRoleIcon", "Role icon", "The group role as an icon on the top edge.")
    detail("showStateIcons", "Ready, summon and phase icons",
        "Ready check, summon, resurrection and other-phase icons on the top edge.")
    detail("showCombatIcons", "Combat and resting icons", "Crossed swords in combat, a moon while resting.",
        unit == "player")
    detail("showHappiness", "Pet happiness", "A hunter pet's happiness on the top edge.", unit == "pet")
    detail("highlightAggro", "Aggro border", "A red border while the unit has aggro.")
    detail("highlightTarget", "Target border", "A white border on your target's frame. Aggro shows first.", group)
    detail("highlightMouseover", "Mouseover highlight", "Lighten the health bar while the pointer is over it.")
    detail("predictIncoming", "Incoming heals", "Heals being cast on the unit, ahead of the health bar.",
        nil, prediction)
    detail("predictAbsorbs", "Damage absorbs", "A strip along the top of the health bar.", nil, prediction)
    detail("predictHealAbsorbs", "Heal absorbs", "Healing the unit will absorb, over the health bar.",
        nil, prediction)
    detail("predictMaxLoss", "Lost maximum health", "The health bar narrows; the lost part shows dark red.",
        nil, prediction)
    detail("estimateHots", "Your heals over time",
        "The healing your heals over time will still do, after incoming heals, as an estimate. Read from the "
            .. "spell text, so English clients only, without healing bonuses. In combat, where the game hides "
            .. "auras, it is timed from your own casts.", info.kind ~= "boss")
    detail("estimateDots", "Your damage over time",
        "An estimate of the damage your damage over time will still do, along the bottom of the health bar. "
            .. "Read from the spell text, so English clients only, without damage bonuses. In combat it is timed "
            .. "from your own casts.", unit ~= "player" and unit ~= "pet" and (not group or info.kind == "boss"))
end

-- The sections after Unit frames, whose frames the loop above adds; Visibility last.
for _, entry in ipairs({
    { type = "header", label = "Cast bars" },
    { type = "toggle", key = "showCastBars", label = "Cast bars on the target and focus",
      description = "Casts and channels above the target and focus frames, and on a bar by each boss.",
      apply = refresh, safe = true },
    { type = "range", key = "castHeight", label = "Their height", min = EXTRA_LIMITS.castHeight[1],
      max = EXTRA_LIMITS.castHeight[2], step = 1,
      description = "The height of the target, focus and boss cast bars.", apply = refresh, safe = true,
      disabled = function() return not db.showCastBars end, disabledReason = "Turn on Cast bars on the target and focus first." },
    { type = "select", key = "castBar.display", label = "Player cast bar", choices = frames.displays,
      description = "AuroUI's bar above the action bars, Blizzard's, both, or none. Move it from the Layout page.",
      apply = refresh, safe = true },
    { type = "range", key = "castBar.width", label = "Player cast bar width", min = EXTRA_LIMITS["castBar.width"][1],
      max = EXTRA_LIMITS["castBar.width"][2], step = 1, description = "The width of AuroUI's player cast bar.", apply = refresh, safe = true,
      disabled = function() return not frames:ShowsOwn(db.castBar.display) end,
      disabledReason = "Choose AuroUI or Both for the player cast bar first." },
    { type = "range", key = "castBar.height", label = "Player cast bar height", min = EXTRA_LIMITS["castBar.height"][1],
      max = EXTRA_LIMITS["castBar.height"][2], step = 1, description = "The height of AuroUI's player cast bar.", apply = refresh, safe = true,
      disabled = function() return not frames:ShowsOwn(db.castBar.display) end,
      disabledReason = "Choose AuroUI or Both for the player cast bar first." },
    { type = "toggle", key = "castBar.showIcon", label = "Player cast bar spell icon",
      description = "The spell's icon at the start of the bar.", apply = refresh, safe = true, disabled = function() return not frames:ShowsOwn(db.castBar.display) end,
      disabledReason = "Choose AuroUI or Both for the player cast bar first." },
    { type = "toggle", key = "castBar.showTime", label = "Player cast bar time left",
      description = "Seconds left at the end of the bar.", apply = refresh, safe = true, disabled = function() return not frames:ShowsOwn(db.castBar.display) end,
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
      description = "Icons grow to fill the box width. When the buffs need more rows than fit, the debuffs step down after combat.",
      disabled = function() return not frames:ShowsOwn(db.playerAuras.display) end,
      disabledReason = "Choose AuroUI or Both for buffs and debuffs first." },
    { type = "select", key = "playerAuras.sort", label = "Sort by", choices = engine.Auras.sorts,
      description = "The order of the icons in each box.", apply = refresh, safe = true, disabled = function() return not frames:ShowsOwn(db.playerAuras.display) end,
      disabledReason = "Choose AuroUI or Both for buffs and debuffs first." },
    { type = "select", key = "playerAuras.growth", label = "Grow toward", choices = frames.auraGrowths,
      description = "The side new icons are added on.", apply = refresh, safe = true,
      disabled = function() return not frames:ShowsOwn(db.playerAuras.display) end,
      disabledReason = "Choose AuroUI or Both for buffs and debuffs first." },
    { type = "range", key = "playerAuras.width", label = "Box width", min = EXTRA_LIMITS["playerAuras.width"][1],
      max = EXTRA_LIMITS["playerAuras.width"][2], step = 1, description = "The width of each box.", apply = refresh, safe = true,
      disabled = function() return not frames:ShowsOwn(db.playerAuras.display) end,
      disabledReason = "Choose AuroUI or Both for buffs and debuffs first." },
    { type = "range", key = "playerAuras.height", label = "Box height", min = EXTRA_LIMITS["playerAuras.height"][1],
      max = EXTRA_LIMITS["playerAuras.height"][2], step = 1, apply = refresh, safe = true,
      description = "The box the mover shows. Many auras flow on below it.",
      disabled = function() return not frames:ShowsOwn(db.playerAuras.display) end,
      disabledReason = "Choose AuroUI or Both for buffs and debuffs first." },
    { type = "toggle", key = "playerAuras.followMinimap", label = "Keep beside the minimap",
      description = "With AuroMaps on, the boxes keep a small gap left of the map wherever it is. Moving a box "
          .. "sideways turns this off; Reset positions turns it on again.",
      apply = refresh, safe = true, disabled = function() return not frames:ShowsOwn(db.playerAuras.display) end,
      disabledReason = "Choose AuroUI or Both for buffs and debuffs first." },
    { type = "toggle", key = "playerAuras.showTime", label = "Time left on each icon",
      description = "Minutes or seconds under each icon.", apply = refresh, safe = true, disabled = function() return not frames:ShowsOwn(db.playerAuras.display) end,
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
    { type = "select", key = "classResources.position", label = "Class resource position",
      choices = frames.classResourcePositions,
      description = "Where the combo point and holy power row and the totem timers sit.", apply = refresh, safe = true,
      disabled = function() return not db.classResources.enabled end, disabledReason = "Turn on Class resources first." },
    { type = "range", key = "classResources.height", label = "Combo point and holy power height",
      min = EXTRA_LIMITS["classResources.height"][1], max = EXTRA_LIMITS["classResources.height"][2], step = 1,
      description = "The height of the combo point and holy power row.", apply = refresh, safe = true,
      disabled = function() return not db.classResources.enabled end, disabledReason = "Turn on Class resources first." },
    { type = "range", key = "classResources.totemSize", label = "Totem icon size",
      min = EXTRA_LIMITS["classResources.totemSize"][1], max = EXTRA_LIMITS["classResources.totemSize"][2], step = 1,
      description = "The size of each totem's icon.", apply = refresh, safe = true,
      disabled = function() return not (db.classResources.enabled and db.classResources.totems) end,
      disabledReason = "Turn on Shaman totem timers first." },
    { type = "header", label = "Raid tools" },
    { type = "toggle", key = "raidTools.enabled", label = "Raid tools",
      description = "A Raid tab with markers, ready and role checks, a pull countdown and group commands, in "
          .. "place of Blizzard's raid manager. Move it from the Layout page.",
      apply = refresh, safe = true },
    { type = "select", key = "raidTools.show", label = "Show the tab", choices = frames.raidToolsShows,
      description = "Buttons you cannot use now are dimmed.", apply = refresh, safe = true,
      disabled = function() return not db.raidTools.enabled end, disabledReason = "Turn on Raid tools first." },
    { type = "select", key = "raidTools.style", label = "Drawer layout", choices = frames.raidToolsStyles,
      description = "Block: rows under a header. Strip: two rows beside the tab, markers on top.", apply = refresh,
      safe = true, disabled = function() return not db.raidTools.enabled end,
      disabledReason = "Turn on Raid tools first." },
    { type = "toggle", key = "raidTools.world", label = "World markers",
      description = "The Unit and Ground switch, for markers on the ground.", apply = refresh, safe = true,
      disabled = function() return not db.raidTools.enabled end, disabledReason = "Turn on Raid tools first." },
    { type = "toggle", key = "raidTools.checks", label = "Checks and pull",
      description = "Ready check, role check and the pull countdown.", apply = refresh, safe = true,
      disabled = function() return not db.raidTools.enabled end, disabledReason = "Turn on Raid tools first." },
    { type = "toggle", key = "raidTools.group", label = "Group commands",
      description = "Convert to raid or party, and everyone is assistant.", apply = refresh, safe = true,
      disabled = function() return not db.raidTools.enabled end, disabledReason = "Turn on Raid tools first." },
    { type = "toggle", key = "raidTools.leave", label = "Leave buttons",
      description = "Leave group and leave instance group.", apply = refresh, safe = true,
      disabled = function() return not db.raidTools.enabled end, disabledReason = "Turn on Raid tools first." },
    { type = "range", key = "raidTools.pull", label = "Pull countdown", min = EXTRA_LIMITS["raidTools.pull"][1],
      max = EXTRA_LIMITS["raidTools.pull"][2], step = 1, format = function(value) return value .. " s" end,
      description = "The countdown the pull button starts.", apply = refresh, safe = true,
      disabled = function() return not db.raidTools.enabled end, disabledReason = "Turn on Raid tools first." },
    { type = "range", key = "raidTools.size", label = "Marker size", min = EXTRA_LIMITS["raidTools.size"][1],
      max = EXTRA_LIMITS["raidTools.size"][2], step = 1,
      description = "The size of the marker buttons in the drawer.", apply = refresh, safe = true,
      disabled = function() return not db.raidTools.enabled end, disabledReason = "Turn on Raid tools first." },
    { type = "toggle", key = "raidTools.panel", label = "Panel behind the drawer",
      description = "A panel in the suite's colors behind the open drawer.", apply = refresh, safe = true,
      disabled = function() return not db.raidTools.enabled end, disabledReason = "Turn on Raid tools first." },
    { type = "toggle", key = "raidTools.autoClose", label = "Close the drawer on its own",
      description = "After a check, the pull or a group command, and when the mouse has been away from it for "
          .. "a few seconds. Escape always closes it.", apply = refresh, safe = true,
      disabled = function() return not db.raidTools.enabled end, disabledReason = "Turn on Raid tools first." },
    { type = "toggle", key = "raidTools.fade", label = "Fade the tab out of combat",
      description = "It comes back while hovered or open.", apply = refresh, safe = true,
      disabled = function() return not db.raidTools.enabled end, disabledReason = "Turn on Raid tools first." },
    { type = "toggle", key = "raidTools.hideBlizzard", label = "Hide Blizzard's raid manager",
      description = "The tab at the left edge of the screen. It comes back when either is turned off.",
      apply = refresh, safe = true,
      disabled = function() return not db.raidTools.enabled end, disabledReason = "Turn on Raid tools first." },
    { type = "header", label = "Visibility" },
    { type = "toggle", key = "fader.enabled", label = "Fade player and pet out of combat",
      description = "They come back in combat, with a target, while casting, when hurt and while hovered.",
      apply = refresh, safe = true },
    { type = "toggle", key = "fader.groups", label = "Fade group frames out of combat",
      description = "The party, raid and main tank frames, by the same rules. Hovering any of them brings "
          .. "the whole group back; members out of range stay dimmer.",
      apply = refresh, safe = true },
    { type = "range", key = "fader.alpha", label = "Faded opacity", min = 0, max = 100, step = 5,
      format = function(value) return value .. "%" end, apply = refresh, safe = true,
      description = "How visible faded frames stay.",
      disabled = function() return not (db.fader.enabled or db.fader.groups) end,
      disabledReason = "Turn on one of the fade options above first." },
    { type = "toggle", key = "fader.focus", label = "Fade the focus frame too",
      description = "The focus frame fades with the player by the same rules.", apply = refresh, safe = true,
      disabled = function() return not db.fader.enabled end,
      disabledReason = "Turn on Fade player and pet out of combat first." },
}) do settings[#settings + 1] = entry end

-- The buff boxes follow AuroMaps' map (see PlayerAuras.lua).
engine:On("LayoutShared", function(name)
    if name ~= "minimapLeft" or not (db and handle and handle:IsEnabled()) then return end
    handle:WhenSafe("followMinimap", function() frames:PlacePlayerAuras(db) end)
end)

-- A layout switch resizes the frames live: Blizzard's sizes in Classic and
-- Modern, the player's own in Aurochs (see Frame.lua's UnitConfig).
engine:On("LayoutPresetChanged", function()
    if not (db and handle and handle:IsEnabled()) then return end
    handle:WhenSafe("layoutStyle", function() apply(true) end)
end)

handle = engine:RegisterModule(addonName, {
    title = "Unit Frames",
    minApi = 1,
    secure = true,
    -- The settings shape. No older shape was released, so there is no migrate.
    version = 6,
    -- Another group addon with a higher weight takes the groups over.
    provides = { partyFrames = 100, raidFrames = 100 },
    enabledByDefault = false,
    -- The page ends with Appearance: follow the suite or use a custom look.
    appearance = true,
    defaults = defaults,
    category = "Frames",
    command = "frames",
    description = "Player, target, focus, pet, party, raid, main tanks, group pets, bosses and flag carriers.",
    settings = settings,
    -- Readability presets: Comfortable is the default size.
    readability = {
        compact = { ["units.party.width"] = 120, ["units.party.height"] = 36, ["units.party.textSize"] = 10,
            ["units.party.auraSize"] = 14, ["units.raid.width"] = 72, ["units.raid.height"] = 36,
            ["units.raid.textSize"] = 10, ["units.raid.auraSize"] = 10 },
        comfortable = { ["units.party.width"] = 140, ["units.party.height"] = 40, ["units.party.textSize"] = 11,
            ["units.party.auraSize"] = 16, ["units.raid.width"] = 104, ["units.raid.height"] = 40,
            ["units.raid.textSize"] = 12, ["units.raid.auraSize"] = 14 },
        summary = { compact = "party 120 x 36, raid 72 x 36, text 10",
            comfortable = "party 140 x 40, text 11, raid 104 x 40, text 12" },
    },
    about = "Replace Blizzard's player, target, focus, pet, party, raid, boss and flag carrier frames with "
        .. "AuroUI's. Each frame's type below can keep Blizzard's instead. Turning this off gives Blizzard's frames back.",
    controls = {
        { label = function() return engine.Layout:IsUnlocked() and "Lock" or "Move" end,
          action = function() onCommand(engine.Layout:IsUnlocked() and "lock" or "unlock") end },
    },
    selfTest = function(add) frames:SelfTest(add, db) end,
    setup = function(saved)
        repair(saved)
        db = saved
        frames.db, frames.handle = saved, handle
        for _, info in ipairs(frames.units) do
            local unit = info.unit
            engine.Layout:Register(addonName, unit, {
                label = info.label,
                default = layoutDefaults(unit, info.position),
                get = function() return db.positions[unit] end,
                size = function()
                    local cfg = frames:UnitConfig(unit, db)
                    return cfg.width, cfg.height
                end,
                isActive = function() return handle:IsEnabled() and frames:ShowsOwn(db.units[unit].display) end,
                apply = function() frames:ApplyPositions(db) end,
            })
        end
        for _, info in ipairs(frames.groups) do
            local unit = info.unit
            engine.Layout:Register(addonName, unit, {
                label = info.label,
                default = layoutDefaults(unit, info.position),
                get = function() return db.positions[unit] end,
                size = function() return frames:GroupSize(info, db) end,
                -- A docked main tank list moves with the raid.
                isActive = function()
                    return handle:IsEnabled() and frames:ShowsOwn(db.units[unit].display) and frames:OwnsGroup(info)
                        and not frames:IsDocked(info, db)
                end,
                apply = function() frames:PlaceGroups(db) end,
            })
        end
        engine.Layout:Register(addonName, "castbar", {
            label = "Player cast bar",
            default = layoutDefaults("castbar", frames.castPositions.castbar),
            get = function() return db.positions.castbar end,
            size = function() return db.castBar.width, db.castBar.height end,
            isActive = function() return handle:IsEnabled() and frames:StandaloneShown(db) end,
            apply = function() frames:PlaceCasts(db) end,
        })
        for _, box in ipairs({ { "buffs", "Player buffs" }, { "debuffs", "Player debuffs" } }) do
            local key = box[1]
            engine.Layout:Register(addonName, key, {
                label = box[2],
                default = layoutDefaults(key, frames.auraPositions[key]),
                get = function() return db.positions[key] end,
                size = function() return db.playerAuras.width, db.playerAuras.height end,
                isActive = function() return handle:IsEnabled() and frames:PlayerAurasShown(db) end,
                apply = function()
                    frames:AuraBoxMoved(db, key)
                    frames:PlacePlayerAuras(db)
                end,
            })
        end
        engine.Layout:Register(addonName, "mirror", {
            label = "Breath and fatigue timers",
            default = layoutDefaults("mirror", frames.castPositions.mirror),
            get = function() return db.positions.mirror end,
            size = function()
                return frames.MIRROR_WIDTH, 3 * frames.MIRROR_HEIGHT + 2 * frames.MIRROR_GAP
            end,
            isActive = function() return handle:IsEnabled() and frames:MirrorShown(db) end,
            apply = function() frames:PlaceCasts(db) end,
        })
        engine.Layout:Register(addonName, "raidTools", {
            label = "Raid tools",
            default = layoutDefaults("raidTools", frames.raidToolsPosition),
            get = function() return db.positions.raidTools end,
            size = function() return 56, 20 end,
            isActive = function() return handle:IsEnabled() and frames:RaidToolsShown(db) end,
            apply = function() frames:PlaceRaidTools(db) end,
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


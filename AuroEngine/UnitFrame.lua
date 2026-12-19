-- Unit frame builder (D6): the secure unit button, its bars and text, and the
-- updaters behind them, shared by AuroFrames and later AuroPlates. Every
-- option comes from the owning module: per frame (cfg), then module-wide
-- (shared), then UnitFrame.defaults. Nothing is looked up by module name.
--
-- Forever restricts unit values (health, power, names) in combat. The rules
-- EverSuit proved are kept:
--   * status bars take restricted values directly;
--   * text gets them as SetFormattedText arguments, never through arithmetic;
--   * the client evaluates color curves from restricted health (gradient,
--     and the full-health fade of "missing" text);
--   * a value that cannot be shown reads "?" and is logged once per frame.
--
-- Frames are created and configured out of combat (they are secure). Updates
-- run any time.
local _, engine = ...
local UnitFrame = {}
engine.UnitFrame = UnitFrame

local isSecret, SafeNumber, SafeString = engine.IsSecret, engine.SafeNumber, engine.SafeString
local Media = engine.Media
local unpack = unpack or table.unpack

UnitFrame.formats = {
    { value = "none", label = "Hidden" },
    { value = "missing", label = "Missing" },
    { value = "current", label = "Current" },
    { value = "maximum", label = "Maximum" },
    { value = "currentMax", label = "Current / maximum" },
    { value = "percent", label = "Percentage" },
    { value = "currentPercent", label = "Current / percentage" },
    { value = "custom", label = "Custom" },
}
UnitFrame.numberStyles = {
    { value = "short", label = "Short (12.3k)" },
    { value = "full", label = "Full (12345)" },
}
UnitFrame.healthColors = {
    { value = "class", label = "Class or reaction" },
    { value = "dark", label = "Dark (missing health shows the color)" },
    { value = "gradient", label = "Green to red by health" },
}
UnitFrame.healthBackgrounds = {
    { value = "auto", label = "Darker bar color" },
    { value = "black", label = "Near black" },
    { value = "class", label = "Dimmed class color" },
}
UnitFrame.textStyles = {
    { value = "blizzard", label = "Blizzard's font" },
    { value = "shadow", label = "Inter with shadow" },
    { value = "outline", label = "Inter outlined" },
    { value = "appearance", label = "Follow Appearance" },
}
UnitFrame.tooltipModes = {
    { value = "always", label = "Always" },
    { value = "notCombat", label = "Out of combat" },
    { value = "modifier", label = "While Shift is held" },
    { value = "never", label = "Never" },
}
UnitFrame.CUSTOM_TAGS = "[cur] [max] [missing] [perc]"
UnitFrame.defaults = {
    width = 187, height = 60, powerHeight = 10, textSize = 11,
    healthFormat = "missing", powerFormat = "none", numberStyle = "short",
    healthCustom = "[cur] / [max]", powerCustom = "[cur]",
    healthColor = "class", healthBackground = "auto",
    nameLength = 0, showName = true, showStatus = true, showValues = true, showRaidTarget = true,
    textStyle = "blizzard", tooltip = "always", vehicle = true,
    -- Where the raid marker sits: "TOP" (centre of the top edge), "LEFT" or "RIGHT" (outside the frame).
    markerSide = "TOP",
    -- A 2D portrait on the frame's LEFT or RIGHT side.
    showPortrait = false, portraitSide = "LEFT",
    -- Opacity (0-100) of an out-of-range unit; nil: no range fading.
    rangeAlpha = nil,
    -- "healers": the power bar only on healers, as Blizzard's raid frames;
    -- the health bar takes its strip on everyone else.
    powerFilter = "all",
    -- Text that fits the health bar: smaller when the bar is short, never
    -- below minTextSize (hidden instead); on the top line when auras sit
    -- inside the bar.
    fitText = true, minTextSize = 10,
    -- Name on the top line and the value on the bottom one when the health
    -- bar has room for both (else one line), so a long name is not cut.
    twoLineText = false,
}
UnitFrame.powerFilters = {
    { value = "all", label = "Everyone" },
    { value = "healers", label = "Healers only" },
}
local MAX_TAGS = 6
local POLL_INTERVAL = 0.25

-- Parts add surfaces to every frame (portrait, detail row, status icons,
-- health prediction, auras: UnitFrameDetails.lua, UnitFramePrediction.lua,
-- UnitFrameAuras.lua). A part
-- is a table with any of:
--   defaults      options it adds to UnitFrame.defaults
--   configure     fn(frame), after the frame's own geometry (out of combat)
--   update        fn(frame), after a full update of an existing unit
--   clear         fn(frame), when the unit is gone
--   unitEvents    { EVENT = fn(frame, event, unit, ...) }, registered for the
--                 frame's unit; only its own reach fn
--   events        { EVENT = fn(frame, event, ...) }, registered unfiltered
UnitFrame.parts = {}
local partEvents = {}   -- event -> { { fn, unit = true|nil } ... }

function UnitFrame:AddPart(part)
    self.parts[#self.parts + 1] = part
    for key, value in pairs(part.defaults or {}) do self.defaults[key] = value end
    for event, fn in pairs(part.unitEvents or {}) do
        partEvents[event] = partEvents[event] or {}
        table.insert(partEvents[event], { fn, unit = true })
    end
    for event, fn in pairs(part.events or {}) do
        partEvents[event] = partEvents[event] or {}
        table.insert(partEvents[event], { fn })
    end
end

local function eachPart(frame, step)
    for _, part in ipairs(UnitFrame.parts) do
        if part[step] then part[step](frame) end
    end
end

-- Options and failures -------------------------------------------------------------

local function option(frame, key)
    local state = frame.auro
    local value = state.cfg and state.cfg[key]
    if value == nil and state.shared then value = state.shared[key] end
    if value == nil then value = UnitFrame.defaults[key] end
    return value
end
UnitFrame.Option = function(_, frame, key) return option(frame, key) end

-- The same lookup without a frame (cfg, then shared, then defaults), for
-- modules laying out frames that may not exist yet.
function UnitFrame:Resolve(cfg, shared, key)
    local value = cfg and cfg[key]
    if value == nil and shared then value = shared[key] end
    if value == nil then value = self.defaults[key] end
    return value
end
UnitFrame.Known = function(_, value, kind) return not isSecret(value) and type(value) == kind end

-- Logged once per frame and kind until it works again.
local function warn(frame, key, message)
    local state = frame.auro
    if state.warned[key] then return end
    state.warned[key] = true
    engine.Log:Warn(state.owner, "unitframe." .. key, message .. " (" .. tostring(frame.unit) .. ").")
    if state.onUnavailable and (key == "health" or key == "healthRange") then state.onUnavailable(frame, key) end
end

local function recovered(frame, key)
    frame.auro.warned[key] = nil
end

local function try(frame, key, message, fn, ...)
    local ok, failure = pcall(fn, ...)
    if ok then recovered(frame, key) else warn(frame, key, message .. ": " .. SafeString(failure, "restricted error")) end
    return ok
end

local function known(value, kind)
    return not isSecret(value) and type(value) == kind
end

-- For parts: the same once-per-frame warnings.
function UnitFrame:Warn(frame, key, message) warn(frame, key, message) end
function UnitFrame:Recovered(frame, key) recovered(frame, key) end
function UnitFrame:Try(frame, key, message, fn, ...) return try(frame, key, message, fn, ...) end

local function present(value)
    return isSecret(value) or value ~= nil
end

-- Numbers ------------------------------------------------------------------------------

-- A number as a format and its argument. Short: 12.3k, 1.2m. A restricted
-- number cannot be abbreviated and shows whole.
function UnitFrame:FormatNumber(value, style)
    local number = SafeNumber(value)
    if number then
        if style == "short" then
            if number >= 1000000 then return "%.1fm", number / 1000000 end
            if number >= 10000 then return "%.1fk", number / 1000 end
        end
        return "%d", math.floor(number + 0.5)
    end
    return "%d", value
end

local function percentOf(unit, power, current, maximum)
    local c, m = SafeNumber(current), SafeNumber(maximum)
    if c and m then return m > 0 and c / m * 100 or 0 end
    local scale = CurveConstants and CurveConstants.ScaleTo100
    local api = power and UnitPowerPercent or UnitHealthPercent
    if scale and type(api) == "function" then
        local ok, value
        if power then ok, value = pcall(api, unit, nil, false, scale) else ok, value = pcall(api, unit, true, scale) end
        if ok and (isSecret(value) or type(value) == "number") then return value end
    end
end

local function missingOf(unit, power, current, maximum)
    local c, m = SafeNumber(current), SafeNumber(maximum)
    if c and m then return math.max(0, m - c) end
    if not power and type(UnitHealthMissing) == "function" then
        local ok, value = pcall(UnitHealthMissing, unit)
        if ok and (isSecret(value) or type(value) == "number") then return value end
    end
end

-- Full health shows no "missing" text. When health is restricted the client
-- fades it instead: white below full, clear at full.
local missingCurve
local function missingFade()
    if missingCurve ~= nil then return missingCurve end
    missingCurve = false
    if type(UnitHealthPercent) ~= "function" or type(CreateColor) ~= "function"
        or not (C_CurveUtil and type(C_CurveUtil.CreateColorCurve) == "function") then return false end
    local ok, curve = pcall(function()
        local c = C_CurveUtil.CreateColorCurve()
        c:AddPoint(0, CreateColor(1, 1, 1, 1))
        c:AddPoint(0.999, CreateColor(1, 1, 1, 1))
        c:AddPoint(1, CreateColor(1, 1, 1, 0))
        return c
    end)
    if ok then missingCurve = curve end
    return missingCurve
end

-- Custom text: [cur], [max], [missing] and [perc] in any order with other
-- text, e.g. "[cur] / [max] ([perc]%)". Each value is a format argument, so
-- restricted values still show. Returns false when part is unavailable.
function UnitFrame:SetCustomText(text, template, values)
    local source = tostring(template or "")
    if source == "" then text:SetText(""); return true end
    local parts, args, count, complete, position = {}, {}, 0, true, 1
    while true do
        local first, last, tag = source:find("%[(%a+)%]", position)
        parts[#parts + 1] = (source:sub(position, first and first - 1 or #source):gsub("%%", "%%%%"))
        if not first then break end
        local fn = values[tag:lower()]
        if fn and count < MAX_TAGS then
            local format, value = fn()
            if not format or not present(value) then format, value, complete = "%s", "?", false end
            count = count + 1
            parts[#parts + 1], args[count] = format, value
        else
            parts[#parts + 1] = (source:sub(first, last):gsub("%%", "%%%%"))
        end
        position = last + 1
    end
    if not pcall(text.SetFormattedText, text, table.concat(parts), unpack(args, 1, count)) then
        text:SetText("?")
        return false
    end
    return complete
end

-- Writes unit's health (or power) into text in mode. Returns true, false
-- (shown as "?": the value is unavailable), or "faded" (restricted full
-- health hidden by the client).
function UnitFrame:SetValueText(text, unit, power, mode, style, template)
    if mode == "none" then text:SetText(""); return true end
    local ok, current, maximum = pcall(function()
        if power then return UnitPower(unit), UnitPowerMax(unit) end
        return UnitHealth(unit), UnitHealthMax(unit)
    end)
    if not ok then text:SetText("?"); return false end
    local function number(value) return self:FormatNumber(value, style) end
    if mode == "custom" then
        return self:SetCustomText(text, template, {
            cur = function() return number(current) end,
            max = function() return number(maximum) end,
            perc = function() return "%.0f", percentOf(unit, power, current, maximum) end,
            missing = function()
                local missing = missingOf(unit, power, current, maximum)
                if present(missing) then return number(missing) end
            end,
        })
    end
    local format, first, second
    local result = true
    if mode == "percent" then
        format, first = "%.0f%%", percentOf(unit, power, current, maximum)
    elseif mode == "currentPercent" then
        format, first = number(current)
        format, second = format .. " / %.0f%%", percentOf(unit, power, current, maximum)
    elseif mode == "missing" then
        first = missingOf(unit, power, current, maximum)
        if known(first, "number") and first == 0 then text:SetText(""); return true end
        if isSecret(first) and not power then
            local curve = missingFade()
            if curve and pcall(function() text:SetTextColor(UnitHealthPercent(unit, false, curve):GetRGBA()) end) then
                result = "faded"
            end
        end
        if present(first) then
            format, first = number(first)
            format = "-" .. format
        end
    elseif mode == "currentMax" then
        local right
        format, first = number(current)
        right, second = number(maximum)
        format = format .. " / " .. right
    elseif mode == "current" then
        format, first = number(current)
    elseif mode == "maximum" then
        format, first = number(maximum)
    end
    if not format or not present(first) or (format:find("/ %.0f", 1, true) and not present(second)) then
        text:SetText("?")
        return false
    end
    if not pcall(text.SetFormattedText, text, format, first, second) then
        text:SetText("?")
        return false
    end
    return result
end

-- Names and status -----------------------------------------------------------------------

-- As Blizzard's frames: Forever's GetUnitName adds surnames, and the player's
-- own follows the client's display-surname setting.
function UnitFrame:DisplayName(unit)
    if type(GetUnitName) ~= "function" then return UnitName(unit) end
    local own = UnitIsUnit and UnitIsUnit(unit, "player")
    if known(own, "boolean") and own and type(RegionalUniqueNamesEnabled) == "function"
        and C_PlayerInfo and type(C_PlayerInfo.ShouldDisplaySurname) == "function" then
        local ok, regional, show = pcall(function()
            return RegionalUniqueNamesEnabled(), C_PlayerInfo.ShouldDisplaySurname()
        end)
        if ok and known(regional, "boolean") and known(show, "boolean") and regional and not show then
            return (UnitName(unit))
        end
    end
    local ok, name = pcall(GetUnitName, unit)
    if ok and present(name) then return name end
    return UnitName(unit)
end

-- The first n characters (UTF-8 aware) of a name, 0 for all. A restricted
-- name cannot be cut and shows whole; the font string still clips it.
function UnitFrame:ShortName(name, n)
    if type(n) ~= "number" or n <= 0 or not known(name, "string") then return name end
    local count = 0
    for position in name:gmatch("()[^\128-\191]") do
        count = count + 1
        if count > n then return name:sub(1, position - 1) end
    end
    return name
end

local function flag(api, unit, expected)
    if type(api) ~= "function" then return false end
    local ok, value = pcall(api, unit)
    return ok and known(value, "boolean") and value == expected
end

-- Offline, Ghost, Feign Death, Dead, AFK or DND; nil when none is known.
function UnitFrame:Status(unit)
    if flag(UnitIsConnected, unit, false) then return "Offline" end
    if flag(UnitIsGhost, unit, true) then return "Ghost" end
    if flag(UnitIsFeignDeath, unit, true) then return "Feign Death" end
    if flag(UnitIsDeadOrGhost, unit, true) then return "Dead" end
    if flag(UnitIsAFK, unit, true) then return "AFK" end
    if flag(UnitIsDND, unit, true) then return "DND" end
end

-- Colors -------------------------------------------------------------------------------------

local function color(table, key)
    local entry = table and key ~= nil and table[key]
    if entry then return entry.r, entry.g, entry.b end
end

-- Player-chosen colors (ENG-90), in place of Blizzard's tables: hostile,
-- neutral and friendly reactions and each power type. The defaults are
-- Blizzard's. nil (the default) keeps Blizzard's tables.
UnitFrame.CUSTOM_COLORS = {
    { key = "hostile", label = "Hostile", color = { 0.8, 0.3, 0.22 } },
    { key = "neutral", label = "Neutral", color = { 0.9, 0.7, 0 } },
    { key = "friendly", label = "Friendly", color = { 0, 0.6, 0.1 } },
    { key = "MANA", label = "Mana", color = { 0, 0, 1 } },
    { key = "RAGE", label = "Rage", color = { 1, 0, 0 } },
    { key = "ENERGY", label = "Energy", color = { 1, 1, 0 } },
    { key = "FOCUS", label = "Focus", color = { 1, 0.5, 0.25 } },
    { key = "RUNIC_POWER", label = "Runic power", color = { 0, 0.82, 1 } },
}
local REACTION_GROUP = { "hostile", "hostile", "hostile", "neutral", "friendly", "friendly", "friendly", "friendly" }

function UnitFrame:SetCustomColors(colors)
    self.customColors = type(colors) == "table" and colors or nil
end

local function custom(key)
    local colors = UnitFrame.customColors
    local entry = colors and key and colors[key]
    if type(entry) == "table" and type(entry[1]) == "number" then return entry[1], entry[2], entry[3] end
end

-- Class color for players, grey for mobs tapped by others, else reaction.
function UnitFrame:UnitColor(unit)
    local player = UnitIsPlayer(unit)
    if known(player, "boolean") and player then
        local _, class = UnitClass(unit)
        if known(class, "string") then
            local r, g, b = color(RAID_CLASS_COLORS, class)
            if r then return r, g, b end
        end
    end
    if flag(UnitIsTapDenied, unit, true) then return 0.5, 0.5, 0.5 end
    local ok, reaction = pcall(UnitReaction, unit, "player")
    if ok and known(reaction, "number") then
        local r, g, b = custom(REACTION_GROUP[reaction])
        if not r then r, g, b = color(FACTION_BAR_COLORS, reaction) end
        if r then return r, g, b end
    end
    return 0.2, 0.55, 0.25
end

function UnitFrame:PowerColor(unit)
    local ok, id, token = pcall(UnitPowerType, unit)
    if ok and known(token, "string") then
        local r, g, b = custom(token)
        if r then return r, g, b end
    end
    if ok and PowerBarColor then
        local r, g, b
        if known(token, "string") then r, g, b = color(PowerBarColor, token) end
        if not r and known(id, "number") then r, g, b = color(PowerBarColor, id) end
        if r then return r, g, b end
    end
    return 0.25, 0.45, 0.75
end

-- Green (full) through yellow (half) to red (empty).
function UnitFrame:HealthGradient(percent)
    local r, g
    if percent > 0.5 then r, g = (1 - percent) * 2, 1 else r, g = 1, percent * 2 end
    return r * 0.8 + 0.1, g * 0.7 + 0.1, 0.1
end

-- The missing-health color behind a bar of r, g, b.
function UnitFrame:HealthBackground(style, r, g, b)
    if style == "black" then return 0.06, 0.06, 0.06 end
    if style == "class" then return r * 0.4, g * 0.4, b * 0.4 end
    return r * 0.22, g * 0.22, b * 0.22
end

-- The gradient is linear between its points, so client color curves
-- reproduce it exactly from restricted health.
local gradientCurves
local function gradient()
    if gradientCurves ~= nil then return gradientCurves end
    gradientCurves = false
    if type(UnitHealthPercent) ~= "function" or type(CreateColor) ~= "function"
        or not (C_CurveUtil and type(C_CurveUtil.CreateColorCurve) == "function") then return false end
    local ok, fill, back = pcall(function()
        local fill, back = C_CurveUtil.CreateColorCurve(), C_CurveUtil.CreateColorCurve()
        for _, percent in ipairs({ 0, 0.5, 1 }) do
            local r, g, b = UnitFrame:HealthGradient(percent)
            fill:AddPoint(percent, CreateColor(r, g, b, 1))
            back:AddPoint(percent, CreateColor(r * 0.22, g * 0.22, b * 0.22, 1))
        end
        return fill, back
    end)
    if ok then gradientCurves = { fill, back } end
    return gradientCurves
end

-- Paints bar (and its background texture bg) in the health gradient from
-- restricted health, through the client's color curves. Returns true when
-- the client drew it (AuroPlates draws hidden nameplate health this way).
function UnitFrame:PaintHealthGradient(bar, bg, unit)
    local curves = gradient()
    if not curves then return false end
    return pcall(function()
        bar:SetStatusBarColor(UnitHealthPercent(unit, false, curves[1]):GetRGB())
        if bg then
            local back = UnitHealthPercent(unit, false, curves[2])
            bg:SetVertexColor(1, 1, 1, 1)
            bg:SetColorTexture(back:GetRGB())
        end
    end)
end

-- The color curve gives for unit's health, evaluated by the client so hidden
-- health works: true, r, g, b, a (the components may be restricted), or
-- false when it cannot.
function UnitFrame:CurveColor(unit, curve)
    if type(UnitHealthPercent) ~= "function" or not curve then return false end
    local ok, r, g, b, a = pcall(function() return UnitHealthPercent(unit, false, curve):GetRGBA() end)
    if ok then return true, r, g, b, a end
    return false
end

local function healthPercent(unit)
    local ok, current, maximum = pcall(function() return UnitHealth(unit), UnitHealthMax(unit) end)
    current, maximum = ok and SafeNumber(current), ok and SafeNumber(maximum)
    if current and maximum and maximum > 0 then return math.max(0, math.min(1, current / maximum)) end
end

-- Text over the health bar: contrast follows the bar; dead and offline grey.
local function paintText(frame)
    local state = frame.auro
    local bar, shade = state.barColor, state.shade or 1
    Media:SetBarTextColor(frame.nameText, bar[1], bar[2], bar[3], shade, shade, shade)
    if not state.valueFaded then Media:SetBarTextColor(frame.valueText, bar[1], bar[2], bar[3], 1, 1, 1) end
    local power = state.powerColor
    Media:SetBarTextColor(frame.powerText, power[1], power[2], power[3], 1, 1, 1)
end

function UnitFrame:UpdateColor(frame)
    local state, unit = frame.auro, frame.unit
    local r, g, b = self:PowerColor(unit)
    frame.power:SetStatusBarColor(r, g, b, 1)
    Media:SetBarBackground(frame.power.bg, r * 0.22, g * 0.22, b * 0.22, 1)
    state.powerColor = { r, g, b }
    r, g, b = self:UnitColor(unit)
    local mode = option(frame, "healthColor")
    local fill, back
    if mode == "dark" then
        fill, back = { 0.16, 0.16, 0.16 }, { r * 0.75, g * 0.75, b * 0.75 }
    elseif mode == "gradient" then
        local percent = healthPercent(unit)
        if percent then
            r, g, b = self:HealthGradient(percent)
        elseif self:PaintHealthGradient(frame.health, frame.health.bg, unit) then
            -- Text contrast for a restricted gradient is sized for its middle color.
            state.barColor = { self:HealthGradient(0.5) }
            paintText(frame)
            return
        end
    end
    if not fill then
        fill = { r, g, b }
        back = { self:HealthBackground(option(frame, "healthBackground"), r, g, b) }
    end
    frame.health:SetStatusBarColor(fill[1], fill[2], fill[3], 1)
    Media:SetBarBackground(frame.health.bg, back[1], back[2], back[3], 1)
    state.barColor = fill
    paintText(frame)
end

-- Updaters -----------------------------------------------------------------------------------

local function setValueText(frame, text, power)
    local state = frame.auro
    local key = power and "powerText" or "healthText"
    local mode = option(frame, power and "powerFormat" or "healthFormat")
    if not option(frame, "showValues") then mode = "none" end
    local wasFaded = not power and state.valueFaded
    local result = UnitFrame:SetValueText(text, frame.unit, power, mode, option(frame, "numberStyle"),
        option(frame, power and "powerCustom" or "healthCustom"))
    if not power then
        state.valueFaded = result == "faded"
        if wasFaded and not state.valueFaded then paintText(frame) end
    end
    if result == false then warn(frame, key, (power and "Power" or "Health") .. " text is unavailable")
    else recovered(frame, key) end
    return result
end

-- The name from the left, the value from the right: centred on the health
-- bar, or on its top line (textTop, textY below the top edge). On two lines
-- the name has the top line to itself and the value sits under it, right.
local function anchorText(frame)
    local state = frame.auro
    local side = state.textTop and "TOP" or ""
    local y = state.textY or 0
    local name, value = frame.nameText, frame.valueText
    if state.twoLines then
        local pad, inset = state.linePad or 1, state.valueInset or 4
        value:ClearAllPoints()
        value:SetPoint("BOTTOMRIGHT", frame.health, "BOTTOMRIGHT", -inset, pad)
        name:ClearAllPoints()
        name:SetPoint("TOPLEFT", frame.health, "TOPLEFT", 4, -pad)
        name:SetPoint("TOPRIGHT", frame.health, "TOPRIGHT", -inset, -pad)
        return
    end
    value:ClearAllPoints()
    value:SetPoint("RIGHT", frame.health, side .. "RIGHT", -(state.valueInset or 4), y)
    name:ClearAllPoints()
    name:SetPoint("LEFT", frame.health, side .. "LEFT", 4, y)
    if state.valueShown then
        name:SetPoint("RIGHT", value, "LEFT", -4, 0)
    else
        name:SetPoint("RIGHT", frame.health, side .. "RIGHT", -(state.valueInset or 4), y)
    end
end

-- The value text gives way to a known status (Dead, Offline...).
local function placeValue(frame, shown)
    local state = frame.auro
    if state.valueShown == shown then return end
    state.valueShown = shown
    frame.valueText:SetShown(shown and not state.textHidden)
    anchorText(frame)
end

function UnitFrame:UpdateHealth(frame)
    local unit, health = frame.unit, frame.health
    local ok, current, maximum = pcall(function() return UnitHealth(unit), UnitHealthMax(unit) end)
    local shown = ok and try(frame, "health", "Health display failed", function()
        health:SetMinMaxValues(0, maximum)
        health:SetValue(current)
    end)
    if not ok then warn(frame, "health", "Health is unavailable") end
    health:SetAlpha(shown and 1 or 0)
    local status = option(frame, "showStatus") and self:Status(unit)
    if status then
        frame.auro.valueFaded = nil
        frame.valueText:SetText(status)
        paintText(frame)
        placeValue(frame, true)
    else
        setValueText(frame, frame.valueText, false)
        local mode = option(frame, "healthFormat")
        placeValue(frame, option(frame, "showValues") and mode ~= "none")
    end
    if option(frame, "healthColor") == "gradient" then self:UpdateColor(frame) end
end

-- Without assigned roles (common on this client) mana users stand in for
-- healers; an unreadable role keeps the bar (EverSuit's rule).
local function showsPower(frame)
    if option(frame, "powerHeight") <= 0 then return false end
    if option(frame, "powerFilter") ~= "healers" then return true end
    local unit = frame.unit
    if type(UnitGroupRolesAssigned) ~= "function" then return true end
    local ok, role = pcall(UnitGroupRolesAssigned, unit)
    if not ok or not known(role, "string") then return true end
    if role ~= "NONE" and role ~= "" then return role == "HEALER" end
    local typeOK, kind = pcall(UnitPowerType, unit)
    if not typeOK or not known(kind, "number") then return true end
    return kind == 0
end

-- Health above the power strip, or over the whole frame when the power bar
-- is off for this unit. Plain bars, so this also runs in combat.
local function layoutBars(frame)
    local state = frame.auro
    local edge, left, right = state.edge, state.barLeft, state.barRight
    local powerHeight = option(frame, "powerHeight")
    local shown = state.powerShown
    local bottom = edge + (shown and powerHeight + edge or 0)
    state.healthRight, state.healthBottom = right, bottom
    state.healthHeight = option(frame, "height") - edge - bottom
    frame.health:ClearAllPoints()
    frame.health:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -edge)
    frame.health:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -right, bottom)
    frame.power:SetShown(shown)
    frame.powerText:SetShown(shown and powerHeight >= 8)
end

function UnitFrame:UpdatePower(frame)
    local unit, power = frame.unit, frame.power
    local state = frame.auro
    local wanted = showsPower(frame)
    if state.edge and wanted ~= state.powerShown then
        state.powerShown = wanted
        layoutBars(frame)
    end
    if wanted then
        local ok, current, maximum = pcall(function() return UnitPower(unit), UnitPowerMax(unit) end)
        local shown = ok and try(frame, "power", "Power display failed", function()
            power:SetMinMaxValues(0, maximum)
            power:SetValue(current)
        end)
        power:SetAlpha(shown and 1 or 0)
    end
    setValueText(frame, frame.powerText, true)
end

-- The room the value text takes beside the name. Restricted text (Forever's
-- health) cannot be measured, and the client fades it at full health, so
-- the name keeps room for a short value ("-9.9k") instead of giving up.
local VALUE_ROOM = 2.8   -- in text sizes
local function valueWidth(frame, size)
    local ok, width = pcall(frame.valueText.GetStringWidth, frame.valueText)
    if ok and known(width, "number") then return width end
    return math.ceil(size * VALUE_ROOM)
end

-- A long name shrinks toward Smallest text before the client cuts it (with
-- Fit text on). Font widths scale with size, so one measure is enough; a
-- restricted name cannot be measured and keeps its size.
local function fitName(frame)
    local state, text = frame.auro, frame.nameText
    local size = state.textSize
    if not (size and state.healthWidth) or state.textHidden or not option(frame, "fitText") then return end
    local fitted = size
    local ok, width = pcall(text.GetStringWidth, text)
    if not (ok and known(width, "number")) then return end
    local room = state.healthWidth - 4 - (state.valueInset or 4)
    if state.valueShown and not state.twoLines then room = room - valueWidth(frame, size) - 4 end
    local natural = width * size / (state.nameSize or size)
    if natural > room and natural > 0 then
        local minimum = math.max(6, math.min(18, option(frame, "minTextSize")))
        fitted = math.max(math.min(minimum, size), math.floor(size * room / natural))
    end
    if fitted ~= state.nameSize then
        state.nameSize = fitted
        UnitFrame:SetTextStyle(text, fitted, option(frame, "textStyle"))
    end
end

function UnitFrame:UpdateName(frame)
    local text = frame.nameText
    if not option(frame, "showName") then text:SetText(""); return end
    local name = self:ShortName(self:DisplayName(frame.unit), option(frame, "nameLength"))
    if not try(frame, "name", "The unit name cannot be shown", text.SetText, text, name) then text:SetText("?") end
    fitName(frame)
end

-- Range fading on top of the status and fader opacity. Forever restricts
-- range; the client then applies it. The player's own unit never fades.
local function applyAlpha(frame)
    local state = frame.auro
    local base = state.baseAlpha or 1
    if state.offline then frame:SetAlpha(math.min(0.5, base)); return end
    local range = option(frame, "rangeAlpha")
    if type(range) ~= "number" or type(UnitInRange) ~= "function" then frame:SetAlpha(base); return end
    local far = math.max(0, math.min(100, range)) / 100 * base
    local ok, inRange, checked = pcall(UnitInRange, frame.unit)
    if not ok then frame:SetAlpha(base); return end
    if isSecret(inRange) or isSecret(checked) then
        local own = UnitIsUnit and UnitIsUnit(frame.unit, "player")
        if known(own, "boolean") and not own and frame.SetAlphaFromBoolean then
            if not pcall(frame.SetAlphaFromBoolean, frame, inRange, base, far) then frame:SetAlpha(base) end
        else
            frame:SetAlpha(base)
        end
    elseif checked and not inRange then
        frame:SetAlpha(far)
    else
        frame:SetAlpha(base)
    end
end

function UnitFrame:UpdateStatus(frame)
    local state, unit = frame.auro, frame.unit
    state.offline = flag(UnitIsConnected, unit, false)
    state.shade = (state.offline or flag(UnitIsDeadOrGhost, unit, true)) and 0.6 or 1
    paintText(frame)
    applyAlpha(frame)
end

-- A fader (or any module) dims the frame; status and range dimming stay below it.
function UnitFrame:SetBaseAlpha(frame, alpha)
    if frame.auro.baseAlpha == alpha then return end
    frame.auro.baseAlpha = alpha
    applyAlpha(frame)
end

local warnedMarker
function UnitFrame:UpdateRaidTarget(frame)
    local icon = frame.raidTarget
    if not option(frame, "showRaidTarget") or type(GetRaidTargetIndex) ~= "function" then icon:Hide(); return end
    local ok, index = pcall(GetRaidTargetIndex, frame.unit)
    if not ok then
        warn(frame, "marker", "Raid target update failed: " .. SafeString(index, "restricted error"))
        icon:Hide()
        return
    end
    recovered(frame, "marker")
    local shown = false
    if isSecret(index) then
        if icon.SetSpriteSheetCell then
            shown = pcall(icon.SetSpriteSheetCell, icon, index, 4, 4)
        elseif not warnedMarker then
            warnedMarker = true
            engine.Log:Warn(frame.auro.owner, "unitframe.marker", "Restricted raid target markers cannot be shown on this client.")
        end
    elseif type(index) == "number" and index >= 1 and index <= 8 and index % 1 == 0 then
        if icon.SetSpriteSheetCell then
            icon:SetSpriteSheetCell(index, 4, 4)
        else
            local column, row = (index - 1) % 4, math.floor((index - 1) / 4)
            icon:SetTexCoord(column / 4, (column + 1) / 4, row / 4, (row + 1) / 4)
        end
        shown = true
    end
    icon:SetShown(shown)
end

local function exists(unit)
    local ok, value = pcall(UnitExists, unit)
    return ok and (isSecret(value) or value == true)
end

function UnitFrame:Update(frame)
    if not exists(frame.unit) then
        frame.nameText:SetText("")
        frame.valueText:SetText("")
        frame.powerText:SetText("")
        frame.raidTarget:Hide()
        eachPart(frame, "clear")
        return
    end
    self:UpdateColor(frame)
    self:UpdateHealth(frame)
    self:UpdatePower(frame)
    self:UpdateName(frame)
    self:UpdateStatus(frame)
    self:UpdateRaidTarget(frame)
    eachPart(frame, "update")
    if frame.auro.onUpdate then frame.auro.onUpdate(frame) end
end

-- Events -----------------------------------------------------------------------------------------

local HEALTH = { UNIT_HEALTH = true, UNIT_MAXHEALTH = true }
local POWER = { UNIT_POWER_UPDATE = true, UNIT_MAXPOWER = true, UNIT_DISPLAYPOWER = true }
local STATUS = { UNIT_CONNECTION = true, UNIT_FLAGS = true, UNIT_FACTION = true, PLAYER_FLAGS_CHANGED = true }
local UNIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
    "UNIT_NAME_UPDATE", "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_FACTION", "PLAYER_FLAGS_CHANGED" }
local warnedEvents = {}

local function registerUnit(frame, event, unit)
    if pcall(frame.RegisterUnitEvent, frame, event, unit) then return end
    if pcall(frame.RegisterEvent, frame, event) and not warnedEvents[event] then
        warnedEvents[event] = true
        engine.Log:Warn(frame.auro.owner, "unitframe.events",
            "Unit-filtered " .. event .. " is unavailable; using unfiltered events.")
    end
end

-- Group tokens shift when someone joins or leaves: raid3 leaving makes the
-- next member raid3. A header's button keeps its token then, so no unit
-- change reaches it; the roster event redraws it, in combat too, as
-- Blizzard's raid frames do. Pet tokens also follow their owner's pet.
local function groupToken(unit)
    return unit:match("^party%d+$") ~= nil or unit:match("^raid%d+$") ~= nil
        or unit:match("^partypet%d+$") ~= nil or unit:match("^raidpet%d+$") ~= nil
end
local function petOwner(unit)
    local kind, index = unit:match("^(%a+)pet(%d+)$")
    if kind == "party" or kind == "raid" then return kind .. index end
    if unit == "pet" then return "player" end
end
local ROSTER = { GROUP_ROSTER_UPDATE = true, UNIT_PET = true }

-- Tokens without events of their own ("targettarget") are polled while shown, as Blizzard's are.
local function polled(unit)
    return unit:find("target$") ~= nil and unit ~= "target"
end

local function registerEvents(frame)
    frame:UnregisterAllEvents()
    local unit = frame.unit
    local core = {}
    frame.auro.coreEvents = core
    for _, event in ipairs(UNIT_EVENTS) do registerUnit(frame, event, unit) end
    if option(frame, "rangeAlpha") then registerUnit(frame, "UNIT_IN_RANGE_UPDATE", unit) end
    -- Roles decide the power bar on healers-only frames.
    if option(frame, "powerFilter") == "healers" and pcall(frame.RegisterEvent, frame, "PLAYER_ROLES_ASSIGNED") then
        core.PLAYER_ROLES_ASSIGNED = true
    end
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("RAID_TARGET_UPDATE")
    core.PLAYER_ENTERING_WORLD = true
    local base = unit:match("^(.-)target$")
    if unit == "target" or base == "target" then
        frame:RegisterEvent("PLAYER_TARGET_CHANGED")
        core.PLAYER_TARGET_CHANGED = true
    end
    if unit == "focus" or base == "focus" then
        frame:RegisterEvent("PLAYER_FOCUS_CHANGED")
        core.PLAYER_FOCUS_CHANGED = true
    end
    if base and base ~= "" then
        registerUnit(frame, "UNIT_TARGET", base)
        core.UNIT_TARGET = true
    end
    if groupToken(unit) then
        frame:RegisterEvent("GROUP_ROSTER_UPDATE")
        core.GROUP_ROSTER_UPDATE = true
    end
    local owner = petOwner(unit)
    if owner then
        registerUnit(frame, "UNIT_PET", owner)
        core.UNIT_PET = true
    end
    -- Parts' events; one the client does not have is skipped quietly.
    for _, part in ipairs(UnitFrame.parts) do
        for event in pairs(part.unitEvents or {}) do
            if not pcall(frame.RegisterUnitEvent, frame, event, unit) then pcall(frame.RegisterEvent, frame, event) end
        end
        for event in pairs(part.events or {}) do pcall(frame.RegisterEvent, frame, event) end
    end
end

local function runParts(frame, handlers, event, unit, ...)
    for _, entry in ipairs(handlers) do
        if not entry.unit or unit == frame.unit then entry[1](frame, event, unit, ...) end
    end
end

local function onEvent(frame, event, unit, ...)
    local handlers = partEvents[event]
    -- The member behind a group token changed: redraw all of it. A hidden
    -- cell redraws when it shows.
    if ROSTER[event] and frame.auro.coreEvents and frame.auro.coreEvents[event] then
        if handlers then runParts(frame, handlers, event, unit, ...) end
        if frame:IsShown() then UnitFrame:Update(frame) end
        return
    end
    if event == "RAID_TARGET_UPDATE" then
        UnitFrame:UpdateRaidTarget(frame)
        if handlers then runParts(frame, handlers, event, unit, ...) end
        return
    end
    local own = HEALTH[event] or POWER[event] or STATUS[event] or event == "UNIT_NAME_UPDATE"
        or event == "UNIT_IN_RANGE_UPDATE"
    if handlers and not own then
        runParts(frame, handlers, event, unit, ...)
        -- An event the frame also follows for itself (its target changing).
        if frame.auro.coreEvents and frame.auro.coreEvents[event] then UnitFrame:Update(frame) end
        return
    end
    if own then
        if unit ~= frame.unit then return end
        if not exists(frame.unit) then UnitFrame:Update(frame); return end
    end
    if handlers then runParts(frame, handlers, event, unit, ...) end
    if HEALTH[event] then
        UnitFrame:UpdateHealth(frame)
        UnitFrame:UpdateStatus(frame)
    elseif POWER[event] then
        if event == "UNIT_DISPLAYPOWER" then UnitFrame:UpdateColor(frame) end
        UnitFrame:UpdatePower(frame)
    elseif event == "UNIT_IN_RANGE_UPDATE" then
        applyAlpha(frame)
    elseif event == "UNIT_NAME_UPDATE" then
        UnitFrame:UpdateName(frame)
    elseif STATUS[event] then
        UnitFrame:UpdateColor(frame)
        UnitFrame:UpdateHealth(frame)
        UnitFrame:UpdateStatus(frame)
    else
        UnitFrame:Update(frame)
    end
end

local function poll(frame, elapsed)
    local state = frame.auro
    state.elapsed = (state.elapsed or 0) + elapsed
    if state.elapsed < POLL_INTERVAL then return end
    state.elapsed = 0
    UnitFrame:Update(frame)
end

-- Tooltips -----------------------------------------------------------------------------------------

local hovered
function UnitFrame:TooltipAllowed(frame)
    local mode = option(frame, "tooltip")
    if mode == "never" then return false end
    if mode == "notCombat" then return not InCombatLockdown() end
    if mode == "modifier" then return type(IsShiftKeyDown) == "function" and IsShiftKeyDown() and true or false end
    return true
end

-- As Blizzard's frames: the standard tooltip spot, not beside the frame.
local function showTooltip(frame)
    if not UnitFrame:TooltipAllowed(frame) then
        if GameTooltip:GetOwner() == frame then GameTooltip:Hide() end
        return
    end
    if type(GameTooltip_SetDefaultAnchor) == "function" then
        GameTooltip_SetDefaultAnchor(GameTooltip, frame)
    else
        GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    end
    pcall(GameTooltip.SetUnit, GameTooltip, frame.unit)
    GameTooltip:Show()
end

local tooltipDriver = CreateFrame("Frame")
for _, event in ipairs({ "MODIFIER_STATE_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    tooltipDriver:RegisterEvent(event)
end
tooltipDriver:SetScript("OnEvent", function()
    if hovered and hovered:IsShown() then showTooltip(hovered) end
end)

-- Building ------------------------------------------------------------------------------------------

local function bar(frame)
    local status = Media:CreateStatusBar(frame)
    status.bg = status:CreateTexture(nil, "BACKGROUND")
    status.bg:SetAllPoints(status)
    return status
end

local function unitChanged(frame, key, value)
    if key ~= "unit" or value == nil or value == frame.unit then return end
    frame.unit = value
    frame.auro.warned = {}
    if frame.auro.active then registerEvents(frame) end
    if frame.auro.onUnitChanged then frame.auro.onUnitChanged(frame, value) end
    if frame:IsShown() then UnitFrame:Update(frame) end
end

-- options: parent, onEnter(frame), onLeave(frame), onUnitChanged(frame, unit),
-- onUpdate(frame) after full updates, onUnavailable(frame, what) when health
-- cannot be drawn (a module shows Blizzard's frame instead).
function UnitFrame:Create(owner, name, unit, options)
    assert(type(unit) == "string" and unit ~= "", "AuroEngine: a unit frame needs a unit.")
    assert(not InCombatLockdown(), "AuroEngine: unit frames cannot be created during combat.")
    options = options or {}
    local frame = CreateFrame("Button", name, options.parent or UIParent, "SecureUnitButtonTemplate")
    return self:Adopt(owner, frame, unit, options)
end

-- Builds a unit frame on a secure unit button made elsewhere: a group
-- header's child (M5e), whose unit the header sets and changes, in combat
-- too, through the unit attribute. unit: the starting unit (nil: the
-- button's own, or none yet). options as Create, plus watch = false when the
-- owner (a header) shows and hides the button instead of unit watching.
-- Out of combat.
function UnitFrame:Adopt(owner, frame, unit, options)
    assert(type(owner) == "string" and owner ~= "", "AuroEngine: a unit frame owner is required.")
    assert(not InCombatLockdown(), "AuroEngine: unit frames cannot be created during combat.")
    options = options or {}
    unit = unit or SafeString(frame:GetAttribute("unit"), "none")
    frame.unitToken, frame.unit = unit, unit
    -- Parts build these on first use.
    frame.portrait, frame.detailText, frame.prediction, frame.statusIcons, frame.highlight = false, false, false, false, false
    frame.auraRow, frame.dispelBorder, frame.privateAuras = false, false, false
    frame.auro = { owner = owner, warned = {}, barColor = { 0.2, 0.55, 0.25 }, powerColor = { 0.25, 0.45, 0.75 },
        onUnitChanged = options.onUnitChanged, onUnavailable = options.onUnavailable, onUpdate = options.onUpdate,
        watch = options.watch ~= false }
    -- A header's button gets its unit from the header.
    if unit ~= "none" then frame:SetAttribute("unit", unit) end
    frame:SetAttribute("*type1", "target")
    frame:SetAttribute("*type2", "togglemenu")
    frame:RegisterForClicks("AnyUp")
    frame:SetClampedToScreen(true)
    engine.Appearance:SetOwner(frame, owner)
    engine.Skin:Flat(frame, "surface", "border")
    frame.health, frame.power = bar(frame), bar(frame)
    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(frame)
    overlay:SetFrameLevel(frame:GetFrameLevel() + 3)
    frame.overlay = overlay
    -- Blizzard's font from the start: the client refuses text on a font
    -- string without one ("Font not set"), and OnShow or a unit change can
    -- set text before the first layout styles it.
    local function newText(justify)
        local text = overlay:CreateFontString(nil, "OVERLAY")
        Media:SetFixedFont(text, 12, "", nil, true)
        text:SetJustifyH(justify)
        return text
    end
    frame.nameText = newText("LEFT")
    frame.nameText:SetWordWrap(false)
    frame.valueText = newText("RIGHT")
    frame.powerText = newText("RIGHT")
    frame.powerText:SetPoint("RIGHT", frame.power, "RIGHT", -4, 0)
    frame.raidTarget = overlay:CreateTexture(nil, "OVERLAY")
    frame.raidTarget:SetSize(20, 20)
    frame.raidTarget:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    frame.raidTarget:Hide()
    placeValue(frame, true)
    frame:SetScript("OnEvent", onEvent)
    frame:SetScript("OnEnter", function(self)
        hovered = self
        showTooltip(self)
        if options.onEnter then options.onEnter(self) end
    end)
    frame:SetScript("OnLeave", function(self)
        if hovered == self then hovered = nil end
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        if options.onLeave then options.onLeave(self) end
    end)
    frame:HookScript("OnHide", function(self)
        if hovered == self then hovered = nil end
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    frame:HookScript("OnShow", function(self) UnitFrame:Update(self) end)
    frame:HookScript("OnAttributeChanged", unitChanged)
    frame:Hide()
    return frame
end

-- Text in one of UnitFrame.textStyles (also used by cast bars).
local function setTextStyle(text, size, style)
    if style == "appearance" then
        Media:SetFont(text, size, "")
    elseif style == "shadow" then
        Media:SetFixedFont(text, size, "", "Inter", true)
    elseif style == "outline" then
        Media:SetFixedFont(text, size, "OUTLINE", "Inter", false)
    else
        Media:SetFixedFont(text, size, "", nil, true)
    end
end
function UnitFrame:SetTextStyle(text, size, style) setTextStyle(text, size, style) end

local function styleText(frame, text, size)
    setTextStyle(text, size, option(frame, "textStyle"))
end

-- Text in the frame's text style (for parts).
function UnitFrame:StyleText(frame, text, size) styleText(frame, text, size) end

-- Room taken by something attached under the frame (a druid's mana bar): the
-- detail row and the aura row move down by it. Plain frames, any time.
function UnitFrame:SetBelowOffset(frame, offset)
    local state = frame.auro
    if not state or state.belowOffset == offset then return end
    state.belowOffset = offset
    if self.PlaceDetails then self:PlaceDetails(frame) end
    if self.PlaceAuraRow then self:PlaceAuraRow(frame) end
end

-- Fitted text (FRM-32). Sized for the health bar with its power strip, the
-- shortest it gets. With auras inside a compact cell, the text takes the
-- line above them if the minimum fits there (as Blizzard's raid frames);
-- otherwise it stays centred over them. Too short for the minimum: the
-- name and value hide rather than shrink further (EverSuit's rule).
local function fitText(frame)
    local state = frame.auro
    local size = option(frame, "textSize")
    state.textTop, state.textY, state.textHidden = false, 0, false
    if option(frame, "fitText") then
        local minimum = math.max(6, math.min(18, option(frame, "minTextSize")))
        local height = state.healthHeight
        local auras = UnitFrame.InsideAuraHeight and UnitFrame:InsideAuraHeight(frame) or 0
        local room = height - auras - 2
        if auras > 0 and room >= minimum then
            size = math.min(size, room)
            state.textTop, state.textY = true, -(1 + room / 2)
        elseif height - 2 >= minimum then
            size = math.min(size, height - 2)
        else
            size, state.textHidden = minimum, true
            warn(frame, "textFit", "The health bar is too short for text; raise the frame or lower its power bar")
        end
    end
    state.textSize = size
    state.twoLines, state.linePad = false, 0
    local height = state.healthHeight
    if option(frame, "twoLineText") and not state.textTop and not state.textHidden and type(height) == "number"
        and height >= 2 * size + 4 then
        state.twoLines, state.linePad = true, math.max(1, math.floor((height - 2 * size - 2) / 2))
    end
    state.valueInset = 4 + (UnitFrame.BadgeInset and UnitFrame:BadgeInset(frame) or 0)
    frame.nameText:SetShown(not state.textHidden)
    frame.valueText:SetShown(state.valueShown and not state.textHidden)
    return size
end

-- Applies cfg (this frame's options) and shared (the module's) to a frame:
-- size, bars, text style. Out of combat.
function UnitFrame:Configure(frame, cfg, shared)
    assert(not InCombatLockdown(), "AuroEngine: unit frames cannot be configured during combat.")
    local state = frame.auro
    state.cfg, state.shared = cfg, shared
    state.warned = {}
    local width, height = option(frame, "width"), option(frame, "height")
    frame:SetSize(width, height)
    local edge = engine.Pixel:Px(1, frame)
    local powerHeight = option(frame, "powerHeight")
    local power = frame.power
    -- A square 2D portrait on one side, the frame's full height, as Blizzard's.
    local left, right = edge, edge
    if option(frame, "showPortrait") then
        local portrait = frame.portrait
        if not portrait then
            portrait = frame:CreateTexture(nil, "ARTWORK")
            frame.portrait = portrait
        end
        local size = height - 2 * edge
        portrait:ClearAllPoints()
        portrait:SetSize(size, size)
        if option(frame, "portraitSide") == "RIGHT" then
            portrait:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -edge, -edge)
            right = 2 * edge + size
        else
            portrait:SetPoint("TOPLEFT", frame, "TOPLEFT", edge, -edge)
            left = 2 * edge + size
        end
        portrait:Show()
    elseif frame.portrait then
        frame.portrait:Hide()
    end
    state.edge, state.barLeft, state.barRight = edge, left, right
    state.healthWidth = width - left - right
    -- The full strip until the unit is known (healers only decides then).
    state.powerShown = powerHeight > 0
    layoutBars(frame)
    power:ClearAllPoints()
    power:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", left, edge)
    power:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -right, edge)
    power:SetHeight(math.max(powerHeight, 1))
    local requested = option(frame, "textSize")
    local size = fitText(frame)
    styleText(frame, frame.nameText, size)
    state.nameSize = size
    styleText(frame, frame.valueText, size)
    styleText(frame, frame.powerText, math.max(8, requested - 2))
    anchorText(frame)
    local marker, side = frame.raidTarget, option(frame, "markerSide")
    marker:ClearAllPoints()
    if side == "LEFT" then
        marker:SetPoint("RIGHT", frame, "LEFT", -4, 0)
    elseif side == "RIGHT" then
        marker:SetPoint("LEFT", frame, "RIGHT", 4, 0)
    else
        marker:SetPoint("CENTER", frame, "TOP", 0, 0)
    end
    eachPart(frame, "configure")
    if state.active then
        registerEvents(frame)
        self:SetVehicle(frame, option(frame, "vehicle"))
        frame:SetScript("OnUpdate", polled(frame.unitToken) and poll or nil)
        if frame:IsShown() then self:Update(frame) end
    end
    return frame
end

-- The player frame shows the vehicle and the pet frame the player while in
-- a vehicle, by a secure driver on the unit attribute.
function UnitFrame:SetVehicle(frame, enabled)
    local token = frame.unitToken
    if token ~= "player" and token ~= "pet" then return end
    if type(RegisterAttributeDriver) ~= "function" then return end
    if enabled then
        RegisterAttributeDriver(frame, "unit", token == "player" and "[vehicleui] vehicle; player" or "[vehicleui] player; pet")
    else
        UnregisterAttributeDriver(frame, "unit")
        frame:SetAttribute("unit", token)
    end
end

-- Starts a configured frame: events, unit watching, vehicle driver. Out of combat.
function UnitFrame:Activate(frame)
    assert(not InCombatLockdown(), "AuroEngine: unit frames cannot be shown during combat.")
    local state = frame.auro
    assert(state.cfg, "AuroEngine: configure a unit frame before activating it.")
    state.active = true
    registerEvents(frame)
    self:SetVehicle(frame, option(frame, "vehicle"))
    frame:SetScript("OnUpdate", polled(frame.unitToken) and poll or nil)
    if state.watch then RegisterUnitWatch(frame) end
    self:Update(frame)
end

-- Stops a frame (frames cannot be destroyed): no events, no watching, hidden.
function UnitFrame:Deactivate(frame)
    assert(not InCombatLockdown(), "AuroEngine: unit frames cannot be hidden during combat.")
    frame.auro.active = false
    if frame.auro.watch then UnregisterUnitWatch(frame) end
    self:SetVehicle(frame, false)
    frame:UnregisterAllEvents()
    frame:SetScript("OnUpdate", nil)
    frame:Hide()
end

function UnitFrame:IsActive(frame)
    return frame.auro.active == true
end

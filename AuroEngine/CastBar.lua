-- Cast bar (D6): casts, channels and empowered casts of one unit, shared by
-- AuroFrames (the bars on its frames and the standalone player bar) and later
-- AuroPlates. Every option comes from the owning module (cfg), then
-- CastBar.defaults. The bar is not secure, so it can change at any time; the
-- module places it. Only a bar with something to show runs OnUpdate.
--
-- Forever restricts some cast values of other units in combat. The rules
-- EverSuit proved are kept:
--   * names, icons and times go to the client as they are (SetText,
--     SetTexture, SetFormattedText arguments, SetTimerDuration);
--   * a restricted "cannot be interrupted" flag is drawn by the client
--     (SetVertexColorFromBoolean, SetAlphaFromBoolean);
--   * empowered stage marks need readable stage lengths; without them the
--     bar fills without marks.
-- A value that cannot be shown reads "?" and is logged once per bar.
local _, engine = ...
local CastBar = {}
engine.CastBar = CastBar

local isSecret, SafeString = engine.IsSecret, engine.SafeString
local Media = engine.Media

CastBar.defaults = { height = 16, showIcon = true, showTime = true, textStyle = "blizzard", showTarget = false }
-- EverSuit's colors: blue casts and channels, grey when they cannot be
-- interrupted, red when stopped; empowered stage marks in gold.
CastBar.colors = {
    cast = { 0.25, 0.55, 0.9 },
    locked = { 0.55, 0.55, 0.55 },
    stopped = { 0.85, 0.2, 0.2 },
    stage = { 1, 0.82, 0 },
}
-- As Blizzard's bars: an interrupted or failed cast stays a moment, in red.
CastBar.HOLD = 0.75
-- An interrupt reported just after the cast stopped still shows.
local LATE = 0.2
local TICK = 0.05
local MAX_MARKS = 4
local PREVIEW_ICON = 136243

local EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_UPDATE", "UNIT_SPELLCAST_EMPOWER_STOP",
}
local missingEvents = {}   -- events this client does not have, logged once

local function option(bar, key)
    local cfg = bar.auro.cfg
    local value = cfg and cfg[key]
    if value == nil then value = CastBar.defaults[key] end
    return value
end

local function warn(bar, key, message)
    local state = bar.auro
    if state.warned[key] then return end
    state.warned[key] = true
    engine.Log:Warn(state.owner, "castbar." .. key, message .. " (" .. tostring(bar.unit) .. ").")
end

local function recovered(bar, key) bar.auro.warned[key] = nil end

local function try(bar, key, message, fn, ...)
    local ok, failure = pcall(fn, ...)
    if ok then recovered(bar, key) else warn(bar, key, message .. ": " .. SafeString(failure, "restricted error")) end
    return ok
end

local function knownNumber(value)
    return not isSecret(value) and type(value) == "number"
        and value == value and value ~= math.huge and value ~= -math.huge
end

local function knownString(value)
    return not isSecret(value) and type(value) == "string" and value ~= ""
end

local function now()
    return type(GetTime) == "function" and GetTime() or 0
end

function CastBar:IsSupported()
    return type(UnitCastingInfo) == "function" and type(UnitChannelInfo) == "function"
end

-- Drawing --------------------------------------------------------------------------

local function paint(bar, color)
    bar:SetStatusBarColor(color[1], color[2], color[3], 1)
    bar.shield:SetAlpha(1)
end

local function hideMarks(bar)
    for _, mark in ipairs(bar.marks) do mark:Hide() end
end

-- The cast's target under the bar (PLT-06): the unit's target when the cast
-- starts. A restricted name still goes to the client as it is.
local function setTarget(bar)
    bar.target:SetText("")
    if not option(bar, "showTarget") or type(UnitName) ~= "function" then return end
    local ok, name = pcall(UnitName, bar.unit .. "target")
    if not ok or not (isSecret(name) or knownString(name)) then return end
    if not try(bar, "target", "cast target cannot be displayed", bar.target.SetText, bar.target, name) then
        bar.target:SetText("")
    end
end

local function setTime(bar, remaining)
    if not option(bar, "showTime") then return end
    -- Long casts (fishing, channels) drop the decimal so the time stays short.
    local format = (knownNumber(remaining) and remaining >= 10) and "%.0f" or "%.1f"
    if not try(bar, "timeText", "cast time cannot be displayed", bar.time.SetFormattedText, bar.time, format,
        remaining) then
        bar.time:SetText("?")
    end
end

-- Stops the bar's timer and forgets the cast; the bar stays as it is.
local function stopTimer(bar)
    local state = bar.auro
    bar:SetScript("OnUpdate", nil)
    state.start, state.finish, state.duration, state.elapsed = false, false, false, 0
end

-- Hides the bar. A cast that was showing remembers when it stopped, so a
-- late "interrupted" can still be shown.
local function clear(bar)
    local state = bar.auro
    stopTimer(bar)
    if state.casting then state.stoppedAt = now() end
    state.casting, state.holdUntil = false, false
    hideMarks(bar)
    bar:Hide()
end

local function tick(bar, elapsed)
    local state = bar.auro
    state.elapsed = (state.elapsed or 0) + elapsed
    if state.elapsed < TICK then return end
    state.elapsed = 0
    if state.holdUntil then
        if now() >= state.holdUntil then clear(bar) end
        return
    end
    if state.finish then
        local time = now()
        local remaining = math.max(0, state.finish - time)
        if remaining == 0 then clear(bar); return end
        bar:SetValue(state.fillsDown and remaining or math.max(0, time - state.start))
        setTime(bar, remaining)
    elseif state.duration then
        local ok, value = pcall(state.duration.GetRemainingDuration, state.duration)
        if ok and (isSecret(value) or type(value) == "number") then
            recovered(bar, "remaining")
            setTime(bar, value)
        else
            warn(bar, "remaining", "cast remaining time is unavailable")
            bar.time:SetText("?")
            state.duration = false
            bar:SetScript("OnUpdate", nil)
        end
    end
end

-- Empowered casts: a mark between each stage, as Blizzard's bar shows.
local function placeMarks(bar, unit, stages, total)
    hideMarks(bar)
    if not knownNumber(stages) or stages < 2 or not knownNumber(total) or total <= 0 then return end
    if type(GetUnitEmpowerStageDuration) ~= "function" then return end
    local width = bar:GetWidth()
    local at = 0
    for i = 1, math.min(stages - 1, MAX_MARKS) do
        local ok, length = pcall(GetUnitEmpowerStageDuration, unit, i - 1)
        if not ok or not knownNumber(length) then
            hideMarks(bar)
            warn(bar, "stages", "empowered stage lengths are unavailable; the bar shows no stage marks")
            return
        end
        at = at + length / 1000
        local mark = bar.marks[i]
        if not mark then
            mark = bar.overlay:CreateTexture(nil, "ARTWORK")
            mark:SetColorTexture(CastBar.colors.stage[1], CastBar.colors.stage[2], CastBar.colors.stage[3], 1)
            bar.marks[i] = mark
        end
        mark:ClearAllPoints()
        mark:SetSize(engine.Pixel:Px(1, bar), bar:GetHeight())
        mark:SetPoint("CENTER", bar, "LEFT", width * math.min(1, at / total), 0)
        mark:Show()
    end
    recovered(bar, "stages")
end

-- "Cannot be interrupted": grey with a mark. A restricted flag is drawn by
-- the client from the value itself.
local function paintInterruptible(bar, blocked)
    local colors = CastBar.colors
    if isSecret(blocked) then
        paint(bar, colors.cast)
        bar.shield:SetText("X")
        local fill = bar:GetStatusBarTexture()
        local drawn = type(CreateColor) == "function" and fill and fill.SetVertexColorFromBoolean
            and bar.shield.SetAlphaFromBoolean
            and pcall(fill.SetVertexColorFromBoolean, fill, blocked,
                CreateColor(colors.locked[1], colors.locked[2], colors.locked[3], 1),
                CreateColor(colors.cast[1], colors.cast[2], colors.cast[3], 1))
            and pcall(bar.shield.SetAlphaFromBoolean, bar.shield, blocked, 1, 0)
        if drawn then return end
        paint(bar, colors.locked)
        bar.shield:SetText("?")
        warn(bar, "interruptible", "whether a cast can be interrupted is restricted; those casts show grey with ?")
    elseif blocked then
        paint(bar, colors.locked)
        bar.shield:SetText("X")
    else
        paint(bar, colors.cast)
        bar.shield:SetText("")
    end
end

local function showPreview(bar)
    stopTimer(bar)
    local state = bar.auro
    state.casting, state.holdUntil = false, false
    hideMarks(bar)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0.6)
    paint(bar, CastBar.colors.cast)
    bar.label:SetText(option(bar, "previewLabel") or "Cast bar")
    bar.icon:SetTexture(PREVIEW_ICON)
    bar.time:SetText(option(bar, "showTime") and "1.2" or "")
    bar.target:SetText(option(bar, "showTarget") and "Target" or "")
    bar.shield:SetText("")
    bar:Show()
end

-- Red "Interrupted" or "Failed" for a moment.
local function showStopped(bar, text)
    local state = bar.auro
    stopTimer(bar)
    state.casting = false
    state.holdUntil = now() + CastBar.HOLD
    hideMarks(bar)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    paint(bar, CastBar.colors.stopped)
    bar.label:SetText(text)
    bar.time:SetText("")
    bar.target:SetText("")
    bar.shield:SetText("")
    bar:Show()
    bar:SetScript("OnUpdate", tick)
end

-- Reading the cast ----------------------------------------------------------------------

local function query(bar)
    local unit = bar.unit
    local ok, name, text, texture, startMS, endMS, _, castID, blocked = pcall(UnitCastingInfo, unit)
    if not ok then return false, "cast information could not be read: " .. SafeString(name, "restricted error") end
    if isSecret(name) or name ~= nil then
        return true, { name = name, text = text, texture = texture, startMS = startMS, endMS = endMS,
            castID = castID, blocked = blocked }
    end
    local empowered, stages
    ok, name, text, texture, startMS, endMS, _, blocked, _, empowered, stages = pcall(UnitChannelInfo, unit)
    if not ok then return false, "channel information could not be read: " .. SafeString(name, "restricted error") end
    if not isSecret(name) and name == nil then return true, nil end
    return true, { name = name, text = text, texture = texture, startMS = startMS, endMS = endMS,
        blocked = blocked, channel = true, empowered = not isSecret(empowered) and empowered == true, stages = stages }
end

-- As Blizzard's bar: the display text, not the spell name ("Opening", not
-- "Opening - No Text"). The name stands in when there is no text.
local function labelOf(cast)
    local label = cast.name
    if isSecret(cast.text) or (type(cast.text) == "string" and cast.text ~= "") then label = cast.text end
    if not isSecret(label) and type(label) == "string" then label = label:gsub("%s+%-%s+No Text$", "") end
    return label
end

-- The client's own timer drives the fill when it offers one.
local function nativeTimer(bar, cast, fillsDown)
    local api = cast.channel and UnitChannelDuration or UnitCastingDuration
    if type(api) ~= "function" or not bar.SetTimerDuration or not (Enum and Enum.StatusBarTimerDirection) then
        return false
    end
    local ok, duration = pcall(api, bar.unit)
    if not ok or (not isSecret(duration) and duration == nil) then return false end
    local direction = fillsDown and Enum.StatusBarTimerDirection.RemainingTime
        or Enum.StatusBarTimerDirection.ElapsedTime
    if direction == nil or not pcall(bar.SetTimerDuration, bar, duration, nil, direction) then return false end
    -- A restricted duration still drives the fill; its remaining time cannot be read.
    if not isSecret(duration) then bar.auro.duration = duration end
    return true
end

-- Shows the unit's current cast, or hides the bar. Returns whether it shows.
function CastBar:Update(bar)
    local state = bar.auro
    if not state.enabled then return false end
    if state.preview then showPreview(bar); return true end
    stopTimer(bar)
    if not self:IsSupported() then
        warn(bar, "api", "cast information is unavailable")
        clear(bar)
        return false
    end
    recovered(bar, "api")
    local ok, cast = query(bar)
    if not ok then
        warn(bar, "query", cast)
        clear(bar)
        return false
    end
    recovered(bar, "query")
    if not cast then
        if state.holdUntil and now() < state.holdUntil then
            bar:SetScript("OnUpdate", tick)
            return true
        end
        clear(bar)
        return false
    end
    state.holdUntil, state.casting = false, true
    state.castID = knownString(cast.castID) and cast.castID or false
    -- Channels drain; casts and empowered casts fill.
    state.fillsDown = cast.channel and not cast.empowered
    local textOK = try(bar, "label", "cast name cannot be displayed", bar.label.SetText, bar.label, labelOf(cast))
    if not textOK then bar.label:SetText("?") end
    setTarget(bar)
    local iconOK, accepted = pcall(bar.icon.SetTexture, bar.icon, cast.texture)
    if not iconOK or (not isSecret(accepted) and accepted == false) then
        warn(bar, "icon", "cast icon cannot be displayed")
    end
    bar.time:SetText("")
    paintInterruptible(bar, cast.blocked)
    -- Empowered casts are drawn from their numbers so the hold at the last
    -- stage is part of the bar; other casts use the client's timer first.
    local native = not cast.empowered and nativeTimer(bar, cast, state.fillsDown)
    if not native then
        if knownNumber(cast.startMS) and knownNumber(cast.endMS) and cast.endMS > cast.startMS then
            state.start, state.finish = cast.startMS / 1000, cast.endMS / 1000
            if cast.empowered and type(GetUnitEmpowerHoldAtMaxTime) == "function" then
                local holdOK, hold = pcall(GetUnitEmpowerHoldAtMaxTime, bar.unit)
                if holdOK and knownNumber(hold) and hold > 0 then state.finish = state.finish + hold / 1000 end
            end
            bar:SetMinMaxValues(0, state.finish - state.start)
            recovered(bar, "progress")
        elseif cast.empowered and nativeTimer(bar, cast, false) then
            native = true
        else
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(0)
            bar.time:SetText("?")
            warn(bar, "progress", "cast progress is unavailable")
        end
    end
    if native then
        recovered(bar, "progress")
        if not state.duration and option(bar, "showTime") then bar.time:SetText("?") end
    end
    bar:Show()
    if cast.empowered and state.finish then
        placeMarks(bar, bar.unit, cast.stages, state.finish - state.start)
    else
        hideMarks(bar)
    end
    if state.finish or (state.duration and option(bar, "showTime")) then
        tick(bar, TICK)
        if bar:IsShown() and state.casting then bar:SetScript("OnUpdate", tick) end
    end
    return true
end

-- An interrupted cast, or a failed one, shows red for a moment. A queued
-- spell that fails while another cast goes on leaves that cast alone.
local function stopped(bar, event, castID)
    local state = bar.auro
    local recent = state.casting or (state.stoppedAt and now() - state.stoppedAt <= LATE)
    local same = knownString(castID) and state.castID and castID == state.castID
    local other = knownString(castID) and state.castID and castID ~= state.castID
    if state.preview or not recent or other or (event == "UNIT_SPELLCAST_FAILED" and not same) then
        return CastBar:Update(bar)
    end
    if event == "UNIT_SPELLCAST_FAILED" then
        showStopped(bar, FAILED or "Failed")
    else
        showStopped(bar, INTERRUPTED or "Interrupted")
    end
    return true
end

local function onEvent(bar, event, unit, castID)
    if unit ~= bar.unit then return end
    if event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
        stopped(bar, event, castID)
        return
    end
    CastBar:Update(bar)
end

local function register(bar)
    bar:UnregisterAllEvents()
    for _, event in ipairs(EVENTS) do
        if not pcall(bar.RegisterUnitEvent, bar, event, bar.unit) then
            -- Unfiltered events reach onEvent, which checks the unit.
            if not pcall(bar.RegisterEvent, bar, event) and not missingEvents[event] then
                missingEvents[event] = true
                engine.Log:Debug(bar.auro.owner, "castbar.event", event .. " is not available on this client.")
            end
        end
    end
end

-- Building and options -----------------------------------------------------------------

-- owner: the module's name (appearance and log); parent: the frame it hangs on.
function CastBar:Create(owner, parent, unit)
    assert(type(owner) == "string" and owner ~= "", "AuroEngine: a cast bar owner is required.")
    assert(type(unit) == "string" and unit ~= "", "AuroEngine: a cast bar needs a unit.")
    local bar = CreateFrame("StatusBar", nil, parent or UIParent)
    bar.unit = unit
    bar.auro = { owner = owner, warned = {}, enabled = false, preview = false, casting = false, holdUntil = false,
        stoppedAt = false, castID = false, start = false, finish = false, duration = false, fillsDown = false,
        elapsed = 0 }
    bar.marks = {}
    engine.Appearance:SetOwner(bar, owner)
    Media:StyleStatusBar(bar)
    engine.Skin:Flat(bar, "surface", "border")
    -- Icon and text sit above the fill and the border.
    local overlay = CreateFrame("Frame", nil, bar)
    overlay:SetAllPoints(bar)
    overlay:SetFrameLevel(bar:GetFrameLevel() + 2)
    bar.overlay = overlay
    bar.icon = overlay:CreateTexture(nil, "OVERLAY")
    Media:CropIcon(bar.icon)
    bar.time = overlay:CreateFontString(nil, "OVERLAY")
    bar.time:SetJustifyH("RIGHT")
    bar.shield = overlay:CreateFontString(nil, "OVERLAY")
    bar.shield:SetJustifyH("CENTER")
    bar.label = overlay:CreateFontString(nil, "OVERLAY")
    bar.label:SetJustifyH("LEFT")
    bar.label:SetWordWrap(false)
    -- Under the bar, on the right: the cast's target.
    bar.target = overlay:CreateFontString(nil, "OVERLAY")
    bar.target:SetJustifyH("RIGHT")
    bar.target:SetWordWrap(false)
    bar:SetScript("OnEvent", onEvent)
    bar:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    bar:Hide()
    self:Configure(bar, nil)
    return bar
end

-- cfg: height, showIcon, showTime, showTarget, textStyle (UnitFrame.textStyles),
-- textSize (nil: fitted to the height), previewLabel.
function CastBar:Configure(bar, cfg)
    local state = bar.auro
    state.cfg = cfg
    state.warned = {}
    local height = option(bar, "height")
    bar:SetHeight(height)
    local edge = engine.Pixel:Px(1, bar)
    local showIcon, showTime = option(bar, "showIcon"), option(bar, "showTime")
    local iconSize = height - 2 * edge
    bar.icon:ClearAllPoints()
    bar.icon:SetSize(iconSize, iconSize)
    bar.icon:SetPoint("LEFT", bar.overlay, "LEFT", edge, 0)
    bar.icon:SetShown(showIcon)
    local size = option(bar, "textSize") or math.max(8, math.min(13, height - 6))
    local style = option(bar, "textStyle")
    for _, text in ipairs({ bar.label, bar.time, bar.shield }) do engine.UnitFrame:SetTextStyle(text, size, style) end
    bar.time:ClearAllPoints()
    bar.time:SetPoint("RIGHT", bar.overlay, "RIGHT", -3, 0)
    -- Room for "9.9" or "99" at this size.
    bar.time:SetWidth(showTime and math.max(24, math.ceil(size * 2.4)) or 1)
    bar.time:SetShown(showTime)
    bar.shield:ClearAllPoints()
    bar.shield:SetPoint("RIGHT", bar.time, "LEFT", -2, 0)
    bar.shield:SetWidth(size)
    bar.label:ClearAllPoints()
    bar.label:SetPoint("LEFT", bar.overlay, "LEFT", showIcon and iconSize + 2 * edge + 3 or 4, 0)
    bar.label:SetPoint("RIGHT", bar.shield, "LEFT", -2, 0)
    local showTarget = option(bar, "showTarget")
    engine.UnitFrame:SetTextStyle(bar.target, math.max(8, size - 1), style)
    bar.target:ClearAllPoints()
    bar.target:SetPoint("TOPRIGHT", bar.overlay, "BOTTOMRIGHT", -1, -1)
    bar.target:SetPoint("TOPLEFT", bar.overlay, "BOTTOMLEFT", 1, -1)
    bar.target:SetShown(showTarget)
    if not showTarget then bar.target:SetText("") end
    if state.enabled then self:Update(bar) end
    return bar
end

-- Turns the bar on (listening, showing casts) or off (silent, hidden).
function CastBar:SetEnabled(bar, enabled)
    local state = bar.auro
    state.enabled = enabled and true or false
    if not state.enabled then
        bar:UnregisterAllEvents()
        clear(bar)
        return
    end
    register(bar)
    self:Update(bar)
end

function CastBar:IsEnabled(bar) return bar.auro.enabled end

-- The bar follows another unit (the vehicle while the player drives one).
function CastBar:SetUnit(bar, unit)
    if bar.unit == unit then return end
    bar.unit = unit
    bar.auro.warned = {}
    bar.auro.castID, bar.auro.stoppedAt = false, false
    if bar.auro.enabled then
        register(bar)
        self:Update(bar)
    end
end

-- A sample cast while the layout editor is open, so the bar can be placed.
function CastBar:SetPreview(bar, preview)
    preview = preview and true or false
    if bar.auro.preview == preview then return end
    bar.auro.preview = preview
    if bar.auro.enabled then self:Update(bar) end
end

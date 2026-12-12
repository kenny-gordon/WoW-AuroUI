local _, frames = ...
local isSecret = AuroEngine.IsSecret
local warnedEvents = {}
local castEvents = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}

local function warn(bar, key, message)
    if not bar.failures[key] then
        bar.failures[key] = true
        geterrorhandler()("AuroFrames: " .. message .. " for " .. bar.unit .. ".")
    end
end

local function stop(bar)
    bar:SetScript("OnUpdate", nil)
    bar.start, bar.finish, bar.duration, bar.elapsed = nil, nil, nil, nil
    bar:Hide()
end

local function tick(bar, elapsed)
    bar.elapsed = (bar.elapsed or 0) + elapsed
    if bar.elapsed < 0.05 then return end
    bar.elapsed = 0
    local remaining
    if bar.finish then
        local now = GetTime()
        remaining = math.max(0, bar.finish - now)
        if remaining == 0 then stop(bar); return end
        bar:SetValue(bar.channel and remaining or math.max(0, now - bar.start))
    elseif bar.duration then
        local ok, value = pcall(function() return bar.duration:GetRemainingDuration() end)
        if ok and (isSecret(value) or type(value) == "number") then
            bar.failures.remaining = nil
            remaining = value
        else
            warn(bar, "remaining", "cast remaining time is unavailable")
            bar.time:SetText("?")
            bar.duration = nil
            bar:SetScript("OnUpdate", nil)
        end
    end
    if isSecret(remaining) or type(remaining) == "number" then
        local ok = pcall(bar.time.SetFormattedText, bar.time, "%.1f", remaining)
        if not ok then
            warn(bar, "timeText", "cast time cannot be displayed")
            bar.time:SetText("?")
        else
            bar.failures.timeText = nil
        end
    end
end

local function knownNumber(value)
    return not isSecret(value) and type(value) == "number"
        and value == value and value ~= math.huge and value ~= -math.huge
end

function frames:UpdateCastBar(bar)
    if not bar or not bar.enabled then return end
    stop(bar)
    if type(UnitCastingInfo) ~= "function" or type(UnitChannelInfo) ~= "function" then
        warn(bar, "api", "cast information is unavailable")
        return
    end
    bar.failures.api = nil
    local ok, name, text, texture, startMS, endMS, _, _, blocked = pcall(UnitCastingInfo, bar.unit)
    if not ok then warn(bar, "query", "cast information could not be read: " .. tostring(name)); return end
    local channel = false
    if not isSecret(name) and name == nil then
        ok, name, text, texture, startMS, endMS, _, blocked = pcall(UnitChannelInfo, bar.unit)
        if not ok then warn(bar, "query", "channel information could not be read: " .. tostring(name)); return end
        channel = true
    end
    bar.failures.query = nil
    if not isSecret(name) and name == nil then return end
    bar.channel = channel
    local label = name
    if isSecret(text) or (type(text) == "string" and text ~= "") then label = text end
    local textOK = pcall(bar.label.SetText, bar.label, label)
    local iconOK, accepted = pcall(bar.icon.SetTexture, bar.icon, texture)
    if not isSecret(accepted) and accepted == false then iconOK = false end
    if not textOK or not iconOK then warn(bar, "label", "cast name or icon cannot be displayed") end
    if textOK and iconOK then bar.failures.label = nil end
    if not textOK then bar.label:SetText("?") end
    bar.time:SetText("")
    local restricted = isSecret(blocked)
    if restricted then
        bar:SetStatusBarColor(0.55, 0.55, 0.55, 1)
        bar.shield:SetText("?")
    elseif blocked then
        bar:SetStatusBarColor(0.55, 0.55, 0.55, 1)
        bar.shield:SetText("X")
    else
        bar:SetStatusBarColor(0.25, 0.55, 0.9, 1)
        bar.shield:SetText("")
    end
    local timer
    if channel then timer = UnitChannelDuration else timer = UnitCastingDuration end
    if type(timer) == "function" and bar.SetTimerDuration and Enum and Enum.StatusBarTimerDirection then
        local timerOK, duration = pcall(timer, bar.unit)
        if timerOK and (isSecret(duration) or duration ~= nil) then
            local direction = channel and Enum.StatusBarTimerDirection.RemainingTime
                or Enum.StatusBarTimerDirection.ElapsedTime
            local applied = direction ~= nil and pcall(bar.SetTimerDuration, bar, duration, nil, direction)
            if applied and not isSecret(duration) then bar.duration = duration end
            if applied then bar.nativeTimer = true end
        end
    end
    if not bar.nativeTimer then
        if knownNumber(startMS) and knownNumber(endMS) and endMS > startMS and type(GetTime) == "function" then
            bar.start, bar.finish = startMS / 1000, endMS / 1000
            bar:SetMinMaxValues(0, bar.finish - bar.start)
            bar.failures.progress = nil
        else
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(0)
            bar.time:SetText("?")
            warn(bar, "progress", "cast progress is unavailable")
        end
    elseif not bar.duration then
        bar.time:SetText("?")
    end
    if bar.nativeTimer then bar.failures.progress = nil end
    bar:Show()
    if bar.finish or bar.duration then
        tick(bar, 0.05)
        if bar:IsShown() and (bar.finish or bar.duration) then bar:SetScript("OnUpdate", tick) end
    end
    bar.nativeTimer = nil
end

function frames:CreateCastBar(owner)
    local bar = CreateFrame("StatusBar", nil, owner)
    bar.unit, bar.failures = owner.unit, {}
    bar:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    bar:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -2)
    bar:SetHeight(16)
    local Media = AuroEngine.Media
    Media:StyleStatusBar(bar)
    bar.icon = bar:CreateTexture(nil, "OVERLAY")
    bar.icon:SetSize(14, 14)
    Media:CropIcon(bar.icon)
    bar.icon:SetPoint("LEFT", bar, "LEFT", 1, 0)
    bar.time = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.time:SetPoint("RIGHT", bar, "RIGHT", -2, 0)
    bar.time:SetWidth(32)
    bar.time:SetJustifyH("RIGHT")
    bar.shield = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.shield:SetPoint("RIGHT", bar.time, "LEFT", -2, 0)
    bar.label = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.label:SetPoint("LEFT", bar.icon, "RIGHT", 2, 0)
    bar.label:SetPoint("RIGHT", bar.shield, "LEFT", -2, 0)
    bar.label:SetJustifyH("LEFT")
    bar:SetScript("OnEvent", function(self, _, unit)
        if unit == self.unit then frames:UpdateCastBar(self) end
    end)
    bar:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    bar:Hide()
    return bar
end

function frames:ConfigureCastBar(bar, enabled)
    bar.enabled = enabled
    bar:UnregisterAllEvents()
    if not enabled then stop(bar); return end
    for _, event in ipairs(castEvents) do
        local ok, failure = pcall(bar.RegisterUnitEvent, bar, event, bar.unit)
        if not ok then
            bar:RegisterEvent(event)
            if not warnedEvents[event] then
                warnedEvents[event] = true
                geterrorhandler()("AuroFrames: unit-filtered " .. event
                    .. " is unavailable; using unfiltered events: " .. tostring(failure))
            end
        end
    end
    self:UpdateCastBar(bar)
end

-- The cast bar follows its frame's unit (the vehicle while the player drives one).
function frames:SetCastUnit(bar, unit)
    if bar.unit == unit then return end
    bar.unit = unit
    if bar.enabled then self:ConfigureCastBar(bar, true) end
end

local _, frames = ...

frames.units = {
    { unit = "player", name = "Player", x = -230, y = -140 },
    { unit = "target", name = "Target", x = 230, y = -140 },
    { unit = "focus", name = "Focus", x = 230, y = -200 },
    { unit = "pet", name = "Pet", x = -230, y = -200 },
    { unit = "targettarget", name = "TargetTarget", label = "Target of target", x = 230, y = -260 },
    { unit = "focustarget", name = "FocusTarget", label = "Focus target", x = 450, y = -200 },
}
local units = frames.units
local created = {}
local warnedEvents = {}
local warnedMarker
local isSecret = assert(LibStub("AuroClient-1.0").Secret.IsSecret)

function frames:Position(frame, position)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", position.x, position.y)
end

function frames:ApplyPositions(settings)
    for _, info in ipairs(units) do
        local frame = created[info.unit]
        if frame then self:Position(frame, settings.positions[info.unit]) end
    end
end

local function registerUnitEvent(frame, event, unit)
    local ok, failure = pcall(frame.RegisterUnitEvent, frame, event, unit)
    if not ok then
        frame:RegisterEvent(event)
        if not warnedEvents[event] then
            warnedEvents[event] = true
            geterrorhandler()("AuroFrames: unit-filtered " .. event
                .. " is unavailable; using unfiltered events: " .. tostring(failure))
        end
    end
end

local function updateBar(frame, bar, kind, value, maximum)
    local current, limit
    local ok, failure = pcall(function()
        limit = maximum(frame.unit)
        current = value(frame.unit)
        bar:SetMinMaxValues(0, limit)
        bar:SetValue(current)
    end)
    bar:SetAlpha(ok and 1 or 0)
    if not ok and not bar.failed then
        bar.failed = true
        geterrorhandler()("AuroFrames: " .. kind .. " update failed for " .. frame.unit .. ": " .. tostring(failure))
    elseif ok then
        bar.failed = nil
    end
    return ok, current, limit
end

local function knownFlag(api, unit, expected)
    if type(api) ~= "function" then return false end
    local value = api(unit)
    return not isSecret(value) and value == expected
end

local function unitStatus(unit)
    if knownFlag(UnitIsConnected, unit, false) then return "Offline" end
    if knownFlag(UnitIsGhost, unit, true) then return "Ghost" end
    if knownFlag(UnitIsFeignDeath, unit, true) then return "Feign Death" end
    if knownFlag(UnitIsDeadOrGhost, unit, true) then return "Dead" end
end

local function updateHealthText(frame, ok, current, maximum)
    local text = frame.healthText
    local status = unitStatus(frame.unit)
    local visible = status ~= nil or frame.showHealthText
    if frame.healthTextVisible ~= visible then
        frame.healthTextVisible = visible
        frame.label:ClearAllPoints()
        frame.label:SetPoint("LEFT", frame.health, "LEFT", 5, 0)
        if visible then
            frame.label:SetPoint("RIGHT", text, "LEFT", -5, 0)
            text:Show()
        else
            frame.label:SetPoint("RIGHT", frame.health, "RIGHT", -5, 0)
            text:Hide()
        end
    end
    if status then
        text:SetText(status)
        return
    end
    if not visible then return end
    if not ok then
        text:SetText("?")
        return
    end
    local displayed, failure = pcall(text.SetFormattedText, text, "%d / %d", current, maximum)
    if not displayed then
        text:SetText("?")
        if not text.failed then
            text.failed = true
            geterrorhandler()("AuroFrames: health text update failed for " .. frame.unit .. ": " .. tostring(failure))
        end
    else
        text.failed = nil
    end
end

local function update(frame, updateColors)
    frame.label:SetText(UnitName(frame.unit))
    local ok, current, maximum = updateBar(frame, frame.health, "health", UnitHealth, UnitHealthMax)
    updateHealthText(frame, ok, current, maximum)
    updateBar(frame, frame.power, "power", UnitPower, UnitPowerMax)
    if updateColors then frames:UpdateColors(frame) end
end

local function updateRaidTarget(frame)
    local icon = frame.raidTarget
    if not frame.showRaidTarget then icon:Hide(); return end
    if type(GetRaidTargetIndex) ~= "function" then
        if not warnedMarker then
            warnedMarker = true
            geterrorhandler()("AuroFrames: raid target indicators are unavailable on this client.")
        end
        icon:Hide()
        return
    end
    local ok, index = pcall(GetRaidTargetIndex, frame.unit)
    if not ok then
        if not frame.markerFailed then
            frame.markerFailed = true
            geterrorhandler()("AuroFrames: raid target update failed for " .. frame.unit .. ": " .. tostring(index))
        end
        icon:Hide()
        return
    end
    frame.markerFailed = nil
    local shown = false
    if isSecret(index) then
        if icon.SetSpriteSheetCell then
            shown = pcall(icon.SetSpriteSheetCell, icon, index, 4, 4)
        elseif not warnedMarker then
            warnedMarker = true
            geterrorhandler()("AuroFrames: restricted raid target indicators cannot be displayed.")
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
    if shown then icon:Show() else icon:Hide() end
end

local function makeFrame(info, position)
    local frame = CreateFrame("Button", "AuroFrames" .. info.name, UIParent,
        "SecureUnitButtonTemplate,BackdropTemplate")
    frame.unit = info.unit
    frame:SetSize(200, 36)
    frames:Position(frame, position)
    frame:SetClampedToScreen(true)
    frame:SetAttribute("unit", info.unit)
    frame:SetAttribute("*type1", "target")
    frame:SetAttribute("*type2", "togglemenu")
    frame:RegisterForClicks("AnyUp")
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    frame:SetBackdropColor(0.08, 0.08, 0.08, 0.95)
    frame:SetBackdropBorderColor(0.2, 0.2, 0.2, 1)

    local health = CreateFrame("StatusBar", nil, frame)
    health:SetPoint("TOPLEFT", 1, -1)
    health:SetPoint("BOTTOMRIGHT", -1, 7)
    health:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    health:SetStatusBarColor(0.2, 0.55, 0.25, 1)
    frame.health = health
    frame.healthText = health:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.healthText:SetPoint("RIGHT", health, "RIGHT", -5, 0)
    frame.healthText:SetWidth(90)
    frame.healthText:SetJustifyH("RIGHT")
    frame.label = health:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.label:SetPoint("LEFT", health, "LEFT", 5, 0)
    frame.label:SetPoint("RIGHT", frame.healthText, "LEFT", -5, 0)
    frame.label:SetJustifyH("LEFT")
    local power = CreateFrame("StatusBar", nil, frame)
    power:SetPoint("BOTTOMLEFT", 1, 1)
    power:SetPoint("BOTTOMRIGHT", -1, 1)
    power:SetHeight(5)
    power:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    power:SetStatusBarColor(0.25, 0.45, 0.75, 1)
    frame.power = power
    local markerHolder = CreateFrame("Frame", nil, frame)
    markerHolder:SetAllPoints(frame)
    markerHolder:SetFrameLevel(frame:GetFrameLevel() + 3)
    frame.raidTarget = markerHolder:CreateTexture(nil, "OVERLAY")
    frame.raidTarget:SetSize(20, 20)
    frame.raidTarget:SetPoint("CENTER", frame, "TOP", 0, 0)
    frame.raidTarget:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    frame.raidTarget:Hide()
    frame.castBar = frames:CreateCastBar(frame)
    frame:SetScript("OnShow", function(self) frames:UpdateCastBar(self.castBar) end)
    frame:SetScript("OnEnter", function(self)
        if type(GameTooltip_SetDefaultAnchor) == "function" then
            GameTooltip_SetDefaultAnchor(GameTooltip, self)
        else
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        end
        GameTooltip:SetUnit(self.unit)
        GameTooltip:Show()
    end)
    local function hideTooltip(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end
    frame:SetScript("OnLeave", hideTooltip)
    frame:SetScript("OnHide", hideTooltip)
    frame:SetScript("OnEvent", function(self, event, unit)
        if event == "RAID_TARGET_UPDATE" then
            updateRaidTarget(self)
            return
        end
        if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_TARGET_CHANGED"
            or event == "PLAYER_FOCUS_CHANGED" or unit == self.unit
            or (event == "UNIT_TARGET" and unit == "target")
            or (event == "UNIT_TARGET" and unit == "focus")
            or (event == "UNIT_PET" and unit == "player") then
            local colors = event ~= "UNIT_HEALTH" and event ~= "UNIT_MAXHEALTH"
                and event ~= "UNIT_POWER_UPDATE" and event ~= "UNIT_MAXPOWER"
                and event ~= "UNIT_NAME_UPDATE"
            update(self, colors)
            if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_TARGET_CHANGED"
                or event == "PLAYER_FOCUS_CHANGED" or event == "UNIT_TARGET" or event == "UNIT_PET" then
                updateRaidTarget(self)
                frames:UpdateCastBar(self.castBar)
            end
        end
    end)
    return frame
end

local function configureHealthText(frame, enabled)
    frame.showHealthText = enabled
end

function frames:Apply(settings)
    for _, info in ipairs(units) do
        local frame = created[info.unit]
        local config = settings.units[info.unit]
        if settings.enabled and config.enabled then
            if not frame then
                frame = makeFrame(info, settings.positions[info.unit])
                created[info.unit] = frame
            else
                self:Position(frame, settings.positions[info.unit])
            end
            frame:SetSize(config.width, config.height)
            configureHealthText(frame, settings.showHealthText)
            frame.showRaidTarget = settings.showRaidTarget
            self:ConfigureCastBar(frame.castBar, settings.showCastBars)
            registerUnitEvent(frame, "UNIT_HEALTH", info.unit)
            registerUnitEvent(frame, "UNIT_MAXHEALTH", info.unit)
            registerUnitEvent(frame, "UNIT_POWER_UPDATE", info.unit)
            registerUnitEvent(frame, "UNIT_MAXPOWER", info.unit)
            registerUnitEvent(frame, "UNIT_DISPLAYPOWER", info.unit)
            registerUnitEvent(frame, "UNIT_NAME_UPDATE", info.unit)
            registerUnitEvent(frame, "UNIT_FACTION", info.unit)
            registerUnitEvent(frame, "UNIT_FLAGS", info.unit)
            registerUnitEvent(frame, "UNIT_CONNECTION", info.unit)
            frame:RegisterEvent("PLAYER_ENTERING_WORLD")
            frame:RegisterEvent("RAID_TARGET_UPDATE")
            if info.unit == "target" or info.unit == "targettarget" then
                frame:RegisterEvent("PLAYER_TARGET_CHANGED")
            end
            if info.unit == "targettarget" then registerUnitEvent(frame, "UNIT_TARGET", "target") end
            if info.unit == "focus" or info.unit == "focustarget" then
                frame:RegisterEvent("PLAYER_FOCUS_CHANGED")
            end
            if info.unit == "focustarget" then registerUnitEvent(frame, "UNIT_TARGET", "focus") end
            if info.unit == "pet" then registerUnitEvent(frame, "UNIT_PET", "player") end
            RegisterUnitWatch(frame)
            update(frame, true)
            updateRaidTarget(frame)
        elseif frame then
            self:ConfigureCastBar(frame.castBar, false)
            UnregisterUnitWatch(frame)
            frame:UnregisterAllEvents()
            frame:Hide()
        end
    end
end

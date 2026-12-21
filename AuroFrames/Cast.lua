-- AuroFrames' cast bars and timers, on the engine cast bar (AuroEngine.CastBar):
--   * cast bars above the target and focus frames;
--   * the standalone player cast bar in place of Blizzard's, above the
--     action bars;
--   * breath, fatigue and feign death timers in place of Blizzard's mirror
--     timers, at Blizzard's spot under the top of the screen.
-- The standalone bar and the timers have a frame type like the unit frames
-- (AuroUI, Blizzard, both, hidden). Blizzard's bars stay when the client
-- cannot give AuroUI what it needs to draw them.
local _, frames = ...
local engine = AuroEngine
local CastBar, UnitFrame, Media = engine.CastBar, engine.UnitFrame, engine.Media
local isSecret = engine.IsSecret

frames.castPositions = {
    -- The player cast bar at a fixed height above the bottom panel (Aurochs: 272 on
    -- screen), so a pet bar coming and going leaves it in place.
    castbar = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 228 },
    -- Aurochs: breath and fatigue under the boss row (the arrow tops the stack).
    mirror = { point = "TOP", relPoint = "TOP", x = 0, y = -172 },
}
-- Blizzard Classic and Modern: the cast bar was hidden in the capture (Blizzard's
-- bottom container places it at runtime), so it sits centred above the stance and
-- pet bars; the timers sit just under the navigation arrow (Blizzard's spot,
-- TOP -96, is under it now).
for _, name in ipairs({ "classic", "modern" }) do
    frames.layouts[name].castbar = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 200 }
    frames.layouts[name].mirror = { point = "TOP", relPoint = "TOP", x = 0, y = -118 }
end
frames.MIRROR_WIDTH, frames.MIRROR_HEIGHT, frames.MIRROR_GAP = 220, 18, 4
local MIRROR_COUNT = 3
local MIRROR_TICK = 0.1
-- Timer colors: blue breath, amber fatigue and feign death.
local MIRROR_COLORS = {
    BREATH = { 0.25, 0.6, 1 }, EXHAUSTION = { 1, 0.7, 0.1 }, FEIGNDEATH = { 1, 0.7, 0.1 }, DEATH = { 1, 0.7, 0.1 },
}
local OTHER_COLOR = { 0.7, 0.7, 0.7 }

local standalone, mirror   -- built on first use

local function setBlizzard(group, hide)
    local handle = frames.handle
    if not handle then return end
    if hide then handle:HideBlizzard(group) else handle:RestoreBlizzard(group) end
end

-- Cast bars on frames --------------------------------------------------------------

-- Above the frame: below it hang the detail row, the pet and the target of target.
function frames:CreateCastBar(frame)
    local bar = CastBar:Create("AuroFrames", frame, frame.unit)
    bar:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 2)
    bar:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 2)
    return bar
end

function frames:ConfigureFrameCast(frame, db, enabled)
    local bar = frame.castBar
    if not bar then return end
    if enabled then
        CastBar:Configure(bar, { height = db.castHeight, textStyle = db.textStyle })
        CastBar:SetUnit(bar, frame.unit)
    end
    CastBar:SetEnabled(bar, enabled)
end

-- Standalone player cast bar --------------------------------------------------------

local function playerUnit()
    local frame = frames.created.player
    if frame and UnitFrame:IsActive(frame) then return frame.unit end
    if type(UnitHasVehicleUI) == "function" then
        local ok, vehicle = pcall(UnitHasVehicleUI, "player")
        if ok and not isSecret(vehicle) and vehicle then return "vehicle" end
    end
    return "player"
end

-- The bar shows the vehicle's casts while the player drives one, as the player frame does.
function frames:FollowVehicle()
    if standalone and CastBar:IsEnabled(standalone.bar) then CastBar:SetUnit(standalone.bar, playerUnit()) end
end

local function createStandalone()
    local holder = CreateFrame("Frame", "AuroFramesCastBar", UIParent)
    holder:SetClampedToScreen(true)
    holder.bar = CastBar:Create("AuroFrames", holder, "player")
    holder.bar:SetAllPoints(holder)
    holder:SetScript("OnEvent", function() frames:FollowVehicle() end)
    standalone = holder
    frames.standaloneCast = holder
    return holder
end

function frames:StandaloneShown(db)
    return self:ShowsOwn(db.castBar.display) and CastBar:IsSupported()
end

local function applyStandalone(db, shown)
    local cfg = db.castBar
    local own = shown and frames:StandaloneShown(db)
    if own then
        local holder = standalone or createStandalone()
        holder:SetSize(cfg.width, cfg.height)
        frames:Position(holder, db.positions.castbar)
        CastBar:Configure(holder.bar, { height = cfg.height, showIcon = cfg.showIcon, showTime = cfg.showTime,
            textStyle = db.textStyle, previewLabel = "Player cast bar" })
        holder:UnregisterAllEvents()
        for _, event in ipairs({ "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }) do
            pcall(holder.RegisterUnitEvent, holder, event, "player")
        end
        holder:Show()
        CastBar:SetUnit(holder.bar, playerUnit())
        CastBar:SetPreview(holder.bar, engine.Layout:IsUnlocked())
        CastBar:SetEnabled(holder.bar, true)
    elseif standalone then
        standalone:UnregisterAllEvents()
        CastBar:SetEnabled(standalone.bar, false)
        standalone:Hide()
    end
    -- Blizzard's bar goes only when AuroUI's can draw (or the player chose none).
    local display = cfg.display
    setBlizzard("castbar", shown and (display == "hidden" or (display == "auro" and own)))
end

-- Mirror timers ---------------------------------------------------------------------

function frames:MirrorSupported()
    return type(GetMirrorTimerInfo) == "function"
end

local function knownNumber(value)
    return not isSecret(value) and type(value) == "number" and value == value
end

local function now() return type(GetTime) == "function" and GetTime() or 0 end

-- The timer's value in milliseconds now: the client's, or worked out from its start.
local function current(timer)
    if type(GetMirrorTimerProgress) == "function" then
        local ok, value = pcall(GetMirrorTimerProgress, timer.name)
        if ok and knownNumber(value) then return value end
    end
    if timer.paused then return timer.value end
    return timer.value + timer.scale * (now() - timer.at) * 1000
end

local function paintTimer(bar, timer)
    local value = math.max(0, math.min(timer.max, current(timer)))
    bar:SetValue(value)
    bar.time:SetFormattedText("%.0f", value / 1000)
end

local function layoutTimers(holder)
    local shown = 0
    for _, timer in ipairs(holder.order) do
        shown = shown + 1
        local bar = holder.bars[shown]
        local color = MIRROR_COLORS[timer.name] or OTHER_COLOR
        bar:SetStatusBarColor(color[1], color[2], color[3], 1)
        bar:SetMinMaxValues(0, timer.max)
        bar.label:SetText(timer.label)
        paintTimer(bar, timer)
        bar:Show()
        if shown == MIRROR_COUNT then break end
    end
    for i = shown + 1, MIRROR_COUNT do holder.bars[i]:Hide() end
    holder:SetScript("OnUpdate", shown > 0 and holder.tick or nil)
end

local function startTimer(holder, name, value, maximum, scale, paused, label)
    if isSecret(name) or type(name) ~= "string" or name == "" or name == "UNKNOWN" then return end
    if not knownNumber(value) or not knownNumber(maximum) or maximum <= 0 then return end
    local timer = holder.timers[name]
    if not timer then
        timer = { name = name }
        holder.timers[name] = timer
        holder.order[#holder.order + 1] = timer
    end
    timer.value, timer.max, timer.at = value, maximum, now()
    timer.scale = knownNumber(scale) and scale or -1
    timer.paused = knownNumber(paused) and paused > 0 or false
    timer.label = (not isSecret(label) and type(label) == "string" and label ~= "") and label or name
end

local function stopTimer(holder, name)
    local timer = holder.timers[name]
    if not timer then return end
    holder.timers[name] = nil
    for i, entry in ipairs(holder.order) do
        if entry == timer then table.remove(holder.order, i); break end
    end
end

-- Reads the timers already running (after a reload or a settings change).
local function syncTimers(holder)
    holder.timers, holder.order = {}, {}
    for i = 1, MIRROR_COUNT do
        local ok, name, value, maximum, scale, paused, label = pcall(GetMirrorTimerInfo, i)
        if ok then startTimer(holder, name, value, maximum, scale, paused, label) end
    end
end

local function showPreview(holder)
    holder:SetScript("OnUpdate", nil)
    local bar = holder.bars[1]
    local color = MIRROR_COLORS.BREATH
    bar:SetStatusBarColor(color[1], color[2], color[3], 1)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0.6)
    bar.label:SetText(BREATH_LABEL or "Breath")
    bar.time:SetText("36")
    bar:Show()
    for i = 2, MIRROR_COUNT do holder.bars[i]:Hide() end
end

local function refreshTimers(holder)
    if holder.preview then showPreview(holder) else layoutTimers(holder) end
end

local function onMirrorEvent(holder, event, name, ...)
    if event == "MIRROR_TIMER_START" then
        startTimer(holder, name, ...)
    elseif event == "MIRROR_TIMER_STOP" then
        stopTimer(holder, name)
    elseif event == "MIRROR_TIMER_PAUSE" then
        -- Some clients name the timer; others pause them all.
        local named = not isSecret(name) and type(name) == "string"
        local paused = named and ... or name
        for _, timer in ipairs(holder.order) do
            if not named or timer.name == name then
                timer.value, timer.at = current(timer), now()
                timer.paused = knownNumber(paused) and paused > 0 or false
            end
        end
    else
        syncTimers(holder)
    end
    refreshTimers(holder)
end

local function createMirror()
    local holder = CreateFrame("Frame", "AuroFramesMirrorTimers", UIParent)
    holder:SetClampedToScreen(true)
    holder.bars, holder.timers, holder.order, holder.preview = {}, {}, {}, false
    for i = 1, MIRROR_COUNT do
        local bar = CreateFrame("StatusBar", nil, holder)
        engine.Appearance:SetOwner(bar, "AuroFrames")
        Media:StyleStatusBar(bar)
        engine.Skin:Flat(bar, "surface", "border")
        local overlay = CreateFrame("Frame", nil, bar)
        overlay:SetAllPoints(bar)
        overlay:SetFrameLevel(bar:GetFrameLevel() + 2)
        bar.label = overlay:CreateFontString(nil, "OVERLAY")
        bar.label:SetJustifyH("LEFT")
        bar.label:SetPoint("LEFT", overlay, "LEFT", 4, 0)
        bar.time = overlay:CreateFontString(nil, "OVERLAY")
        bar.time:SetJustifyH("RIGHT")
        bar.time:SetPoint("RIGHT", overlay, "RIGHT", -3, 0)
        bar.label:SetPoint("RIGHT", bar.time, "LEFT", -2, 0)
        bar:Hide()
        holder.bars[i] = bar
    end
    local elapsed = 0
    holder.tick = function(self, delta)
        elapsed = elapsed + delta
        if elapsed < MIRROR_TICK then return end
        elapsed = 0
        for i, timer in ipairs(self.order) do
            if i > MIRROR_COUNT then break end
            paintTimer(self.bars[i], timer)
        end
    end
    holder:SetScript("OnEvent", onMirrorEvent)
    mirror = holder
    frames.mirrorTimers = holder
    return holder
end

function frames:MirrorShown(db)
    return self:ShowsOwn(db.mirror.display) and self:MirrorSupported()
end

local function applyMirror(db, shown)
    local own = shown and frames:MirrorShown(db)
    if own then
        local holder = mirror or createMirror()
        local width, height, gap = frames.MIRROR_WIDTH, frames.MIRROR_HEIGHT, frames.MIRROR_GAP
        holder:SetSize(width, MIRROR_COUNT * height + (MIRROR_COUNT - 1) * gap)
        frames:Position(holder, db.positions.mirror)
        local size = math.max(8, math.min(13, height - 6))
        for i, bar in ipairs(holder.bars) do
            bar:ClearAllPoints()
            bar:SetSize(width, height)
            bar:SetPoint("TOP", holder, "TOP", 0, -(i - 1) * (height + gap))
            UnitFrame:SetTextStyle(bar.label, size, db.textStyle)
            UnitFrame:SetTextStyle(bar.time, size, db.textStyle)
        end
        holder:UnregisterAllEvents()
        for _, event in ipairs({ "MIRROR_TIMER_START", "MIRROR_TIMER_STOP", "MIRROR_TIMER_PAUSE",
            "PLAYER_ENTERING_WORLD" }) do
            pcall(holder.RegisterEvent, holder, event)
        end
        holder.preview = engine.Layout:IsUnlocked()
        syncTimers(holder)
        holder:Show()
        refreshTimers(holder)
    elseif mirror then
        mirror:UnregisterAllEvents()
        mirror:SetScript("OnUpdate", nil)
        mirror.timers, mirror.order = {}, {}
        mirror:Hide()
    end
    local display = db.mirror.display
    setBlizzard("mirrorTimers", shown and (display == "hidden" or (display == "auro" and own)))
end

-- Moves the standalone bar and the timers to their saved positions.
function frames:PlaceCasts(db)
    if standalone then self:Position(standalone, db.positions.castbar) end
    if mirror then self:Position(mirror, db.positions.mirror) end
end

-- Brings the standalone bar and the timers in line with db. shown: the module is on.
function frames:ApplyCasts(db, shown)
    applyStandalone(db, shown)
    applyMirror(db, shown)
end

-- While the layout editor is open they show a sample, so they can be placed.
engine:On("LayoutUnlocked", function(unlocked)
    if standalone and CastBar:IsEnabled(standalone.bar) then CastBar:SetPreview(standalone.bar, unlocked) end
    if mirror and mirror:IsShown() then
        mirror.preview = unlocked and true or false
        if not unlocked then syncTimers(mirror) end
        refreshTimers(mirror)
    end
end)

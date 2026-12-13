-- The meter window (MTR-01 to MTR-05): a header that switches the display
-- (click, right-click or wheel; shift-click reports) and the segment (the
-- label on its right), over class-colored bars. Hover a bar for its top
-- spells, click it for all of them (Breakdown.lua); the wheel scrolls.
-- Unlocked, the header drags the window and a grip resizes it.
local addonName, meter = ...
local engine = AuroEngine
local UI, Skin, Media, Pixel = engine.UI, engine.Skin, engine.Media, engine.Pixel
local IsSecret, SafeNumber = engine.IsSecret, engine.SafeNumber

local HEADER, SEGMENT_WIDTH, PAD = 20, 92, 6
meter.MAX_ROWS, meter.MIN_WIDTH, meter.MAX_WIDTH = 25, 140, 480
-- Threat status 0 to 3: not tanking and low, high, tanking insecurely, tanking.
local THREAT_COLORS = {
    [0] = { 0.69, 0.69, 0.69 }, [1] = { 1, 1, 0.47 }, [2] = { 1, 0.6, 0 }, [3] = { 1, 0.2, 0.2 },
}
meter.THREAT_COLORS = THREAT_COLORS

local function Px(n) return Pixel:Px(n) end
local function measure(value) return SafeNumber(value, 0) end
local function colors() return Skin:GetColors(addonName) end

local function inCombat()
    local check = rawget(_G, "InCombatLockdown")
    return type(check) == "function" and check() and true or false
end
meter.InCombat = inCombat

function meter.ClassColor(class)
    local list = rawget(_G, "RAID_CLASS_COLORS")
    local color = type(class) == "string" and type(list) == "table" and list[class]
    if type(color) == "table" and type(color.r) == "number" then return color.r, color.g, color.b end
    return 0.6, 0.6, 0.6
end

local function rowStep(db) return db.barHeight + db.spacing end
function meter.WindowHeight(db) return HEADER + db.rows * rowStep(db) + 1 end

-- Rows -------------------------------------------------------------------------------------------

local function showTooltip(row)
    if not row.entry then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    meter:FillTooltip(GameTooltip, row.entry)
    GameTooltip:Show()
end

local function createRow(parent)
    local row = Media:CreateStatusBar(parent)
    row:SetMinMaxValues(0, 1)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    Media:CropIcon(row.icon)
    row.icon:Hide()
    row.mark = row:CreateTexture(nil, "OVERLAY")
    row.mark:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.mark:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.mark:Hide()
    row.left = UI.Text(row, "", meter.db.fontSize)
    row.left:SetWordWrap(false)
    row.right = row:CreateFontString(nil, "OVERLAY")
    row.right:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.right:SetJustifyH("RIGHT")
    row.left:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.left:SetPoint("RIGHT", row.right, "LEFT", -4, 0)
    row:EnableMouse(true)
    row:EnableMouseWheel(true)
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseWheel", function(_, delta) meter:Scroll(-delta) end)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" and self.entry then meter:ToggleBreakdown(self.entry, self.index) end
    end)
    return row
end

-- Sizes, fonts and the background opacity.
function meter:Layout()
    local frame, db = self.frame, self.db
    if not frame then return end
    local px, step = Px(1), rowStep(db)
    frame:SetSize(db.width, meter.WindowHeight(db))
    Skin:SetFillAlpha(frame, db.backgroundAlpha)
    for i = 1, math.max(db.rows, #self.rows) do
        local row = self.rows[i]
        if i <= db.rows then
            row = row or createRow(frame)
            row.index = i
            self.rows[i] = row
            row:ClearAllPoints()
            local top = HEADER + (i - 1) * step
            row:SetPoint("TOPLEFT", frame, "TOPLEFT", px, -top)
            row:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -px, -top)
            row:SetHeight(db.barHeight)
            row.icon:SetSize(db.barHeight, db.barHeight)
            row.mark:SetWidth(Px(2))
            Media:SetFont(row.left, db.fontSize)
            Media:SetNumberFont(row.right, db.fontSize, "")
        elseif row then
            row:Hide()
            row.entry = nil
        end
    end
    Media:SetFont(self.title, db.fontSize)
    Media:SetFont(self.segment.text, db.fontSize)
    Media:SetFont(self.empty, db.fontSize)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(meter.MIN_WIDTH, HEADER + step + 1, meter.MAX_WIDTH, HEADER + meter.MAX_ROWS * step + 1)
    end
end

local function setName(text, rank, name, showRank)
    local prefix = showRank and (rank .. ". ") or ""
    if IsSecret(name) then
        if prefix == "" or not pcall(function() text:SetFormattedText("%s%s", prefix, name) end) then
            if not pcall(text.SetText, text, name) then text:SetText(prefix .. "?") end
        end
        return
    end
    text:SetText(prefix .. meter.StripRealm(name))
end

local function setIcon(row, entry, show, height)
    local shown = false
    if show and meter.Present(entry.icon) then shown = pcall(row.icon.SetTexture, row.icon, entry.icon) end
    row.icon:SetShown(shown)
    local x = 4 + (shown and height or 0)
    if row.iconOffset ~= x then
        row.iconOffset = x
        row.left:SetPoint("LEFT", row, "LEFT", x, 0)
    end
end

-- The rows show entries offset + 1 to offset + rows. With "Always show
-- yourself", your entry takes the last row when it is not in view.
function meter:VisibleEntries(entries)
    local rows = self.db.rows
    local offset = math.min(self.offset or 0, math.max(0, #entries - rows))
    self.offset = offset
    local shown = {}
    for i = 1, rows do shown[i] = entries[offset + i] end
    if self.db.pinPlayer then
        for i, entry in ipairs(entries) do
            if entry.isPlayer then
                if i <= offset or i > offset + rows then shown[rows] = entry end
                break
            end
        end
    end
    return shown
end

function meter:UpdateRow(row, entry, mode, info, maximum)
    local snapshot = row.snapshot or {}
    row.snapshot = snapshot
    for key in pairs(snapshot) do snapshot[key] = nil end
    for key, value in pairs(entry) do snapshot[key] = value end
    row.entry = snapshot
    local db, roles = self.db, colors()
    local r, g, b = meter.ClassColor(entry.class)
    row:SetStatusBarColor(r, g, b, 1)
    Media:SetBarBackground(row.bg, r * 0.2, g * 0.2, b * 0.2, 1)
    pcall(row.SetMinMaxValues, row, 0, maximum)
    if not pcall(row.SetValue, row, entry.value) then row:SetValue(0) end
    setIcon(row, entry, db.showIcons and not mode.threat and not mode.noIcon, db.barHeight)
    setName(row.left, entry.rank, entry.name, db.showRank)
    if entry.isPlayer or entry.tanking then
        local mark = entry.tanking and THREAT_COLORS[3] or roles.accent
        row.mark:SetColorTexture(mark[1], mark[2], mark[3], 1)
        row.mark:Show()
    else
        row.mark:Hide()
    end
    local text, value = roles.text, nil
    if mode.threat then
        local percent, warning = SafeNumber(entry.value), db.threatWarning
        if entry.isPlayer and not entry.tanking and percent and warning > 0 and percent >= warning then
            value = THREAT_COLORS[3]
        elseif entry.status and THREAT_COLORS[entry.status] then
            value = THREAT_COLORS[entry.status]
        end
    end
    Media:SetBarTextColor(row.left, r, g, b, text[1], text[2], text[3])
    local shade = value or text
    Media:SetBarTextColor(row.right, r, g, b, shade[1], shade[2], shade[3], value ~= nil)
    self:SetAmountText(row.right, entry, mode, info)
    row.warning = value == THREAT_COLORS[3] and entry.isPlayer or nil
end

function meter:Refresh()
    local frame = self.frame
    if not frame or not frame:IsShown() then return end
    if self.history and not self:HasHistory(self.history.id) then self.history = nil end
    local mode = self:Mode()
    self.title:SetText(mode.label)
    local entries, reason, info = self:Read(mode)
    entries, info = entries or {}, info or {}
    self.info = info
    local label
    if mode.threat then
        label = info.target or "Target"
    else
        local time = meter.FormatTime(info.duration)
        label = self:SegmentLabel() .. (time and ("  " .. time) or "")
    end
    self.segment.text:SetText(label)
    self.empty:SetText(#entries == 0 and (reason or "No data yet.") or "")
    local maximum = info.max
    if not IsSecret(maximum) and (SafeNumber(maximum) or 0) <= 0 then maximum = 1 end
    local shown = self:VisibleEntries(entries)
    for i, row in ipairs(self.rows) do
        local entry = i <= self.db.rows and shown[i] or nil
        row:SetShown(entry ~= nil)
        if entry then
            self:UpdateRow(row, entry, mode, info, maximum)
            if GameTooltip:GetOwner() == row and GameTooltip:IsShown() then showTooltip(row) end
        else
            row.entry = nil
        end
    end
    self.listSize = #entries
    self:RefreshBreakdown()
end

-- A burst of meter or threat events becomes one refresh.
function meter:QueueRefresh()
    if not self.frame then return end
    self.handle:Coalesce("refresh", function() meter:Refresh() end, 0.2)
end

-- Per-second values and durations change between meter events: while in
-- combat and shown, the meter refreshes every second.
function meter:Tick()
    if self:Mode().threat or not (self.frame and self.frame:IsShown()) or not inCombat() then return end
    self.handle:Ticker("combat", 1, function()
        if not (meter.active and inCombat() and meter.frame:IsShown()) or meter:Mode().threat then return false end
        meter:Refresh()
    end)
end

function meter:Scroll(step)
    local maxOffset = math.max(0, (self.listSize or 0) - self.db.rows)
    local offset = math.max(0, math.min(maxOffset, (self.offset or 0) + step))
    if offset == (self.offset or 0) then return end
    self.offset = offset
    self:Refresh()
end

-- Tooltips (MTR-04) ------------------------------------------------------------------------------

local function line(tip, left, right)
    local roles = colors()
    tip:AddDoubleLine(left, right, roles.muted[1], roles.muted[2], roles.muted[3], roles.text[1], roles.text[2],
        roles.text[3])
end

local function note(tip, text)
    local muted = colors().muted
    tip:AddLine(text, muted[1], muted[2], muted[3], true)
end

function meter:FillTooltip(tip, entry)
    local mode, info = self:Mode(), self.info or {}
    local r, g, b = meter.ClassColor(entry.class)
    local name = entry.name
    if not IsSecret(name) then name = meter.StripRealm(name) end
    if not pcall(tip.SetText, tip, name, r, g, b) then tip:SetText("?", r, g, b) end
    if mode.threat then
        local scaled, raw, threat = SafeNumber(entry.value), SafeNumber(entry.raw), SafeNumber(entry.threat)
        local red = THREAT_COLORS[3]
        if entry.tanking then tip:AddLine("Has aggro", red[1], red[2], red[3]) end
        if scaled then line(tip, "Threat", string.format("%d%%", math.floor(scaled + 0.5))) end
        if raw then line(tip, "Of the tank's threat", string.format("%d%%", math.floor(raw + 0.5))) end
        if threat then line(tip, "Threat value", meter.Short(threat / 100)) end
        note(tip, "Aggro moves at 110% of the tank's threat in melee range, 130% at range.")
        return
    end
    line(tip, "Rank", tostring(entry.rank or "?"))
    local value, total = SafeNumber(entry.value), SafeNumber(info.total)
    if value then line(tip, mode.label, meter.Short(value)) end
    local perSecond = mode.perSecond and SafeNumber(entry.perSecond)
    if perSecond then line(tip, "Per second", meter.Short(perSecond)) end
    if value and total and total > 0 then line(tip, "Share", string.format("%.1f%%", value / total * 100)) end
    if not value then return note(tip, "Exact values are restricted in combat.") end
    local spells, restricted, sourceTotal = self:ReadBreakdown(mode, entry, 6)
    if spells and #spells > 0 then
        tip:AddLine(" ")
        local base = sourceTotal and sourceTotal > 0 and sourceTotal or value
        for _, spell in ipairs(spells) do
            local label = spell.creature and (spell.name .. " (" .. spell.creature .. ")") or spell.name
            local share = base > 0 and string.format(" (%d%%)", math.floor(spell.amount / base * 100 + 0.5)) or ""
            line(tip, label, meter.Short(spell.amount) .. share)
        end
    elseif restricted then
        note(tip, "Spell details appear after combat.")
    end
    if mode.id ~= "deaths" or entry.deathRecapID then note(tip, "Click for the full breakdown.") end
end

-- Display and segment (MTR-03) -------------------------------------------------------------------

local function changed()
    meter.offset = 0
    meter:Refresh()
    meter:Tick()
end
meter.Changed = changed

function meter:SetMode(id)
    local mode = self:ModeById(id)
    if not (mode and self:IsModeAvailable(mode)) then return false end
    self.db.mode = id
    if mode.threat then self:HideBreakdown() end
    changed()
    return true
end

function meter:CycleMode(step)
    local available, current, index = self:AvailableModes(), self:Mode(), 1
    if #available == 0 then return end
    for i, mode in ipairs(available) do
        if mode == current then index = i end
    end
    self:SetMode(available[(index - 1 + step) % #available + 1].id)
end

function meter:SetSegment(key)
    self.history = nil
    self.db.segment = self.SEGMENTS[key] and key or "current"
    changed()
end

function meter:SetHistory(session)
    self.history = session
    changed()
end

-- Current, Overall, then past fights newest first, and round again.
function meter:StepSegment(step)
    local ring = { "current", "overall" }
    for _, session in ipairs(self:GetHistory()) do ring[#ring + 1] = session end
    local index = 1
    for i, item in ipairs(ring) do
        if (self.history and type(item) == "table" and item.id == self.history.id)
            or (not self.history and item == self.db.segment) then
            index = i
        end
    end
    local target = ring[(index - 1 + step) % #ring + 1]
    if type(target) == "table" then self:SetHistory(target) else self:SetSegment(target) end
end

-- Position and size (MTR-05) ---------------------------------------------------------------------

function meter:PlaceWindow()
    if self.frame then engine.Layout:Place(self.frame, self.db.position) end
end

-- Keeps the window's spot in its own anchor (BOTTOMLEFT by default).
function meter:SavePosition()
    local frame = self.frame
    local x, y = frame:GetCenter()
    local px, py = UIParent:GetCenter()
    if not (x and y and px and py) then return end
    local scale = (frame:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local position = self.db.position
    position.x, position.y = engine.Layout:OffsetsFor(position, x * scale - px, y * scale - py,
        measure(frame:GetWidth()) * scale, measure(frame:GetHeight()) * scale)
    self:PlaceWindow()
    engine:Fire("LayoutChanged", addonName, "window")
end

-- After a resize: the width, and as many whole bars as fit.
function meter:FinishSizing()
    local frame, db = self.frame, self.db
    local width = math.floor(measure(frame:GetWidth()) + 0.5)
    db.width = math.max(meter.MIN_WIDTH, math.min(meter.MAX_WIDTH, width))
    local rows = math.floor((measure(frame:GetHeight()) - HEADER - 1) / rowStep(db) + 0.5)
    db.rows = math.max(1, math.min(meter.MAX_ROWS, rows))
    self:Layout()
    self:SavePosition()
    self:Refresh()
end

function meter:SetUnlocked(on)
    self.unlocked = on and true or nil
    if self.dragging then
        self.dragging = nil
        self.frame:StopMovingOrSizing()
        self:SavePosition()
    end
    if self.grip then self.grip:SetShown(self.unlocked == true) end
end

-- The window -------------------------------------------------------------------------------------

local function headerHelp()
    return "Click or wheel: change the display (right-click goes back).\nShift-click: report to chat."
        .. (meter.unlocked and "\nDrag: move the meter." or "")
end

local function segmentHelp()
    if meter:Mode().threat then return "Threat on your target, or on your target's target." end
    return "Click or wheel: Current, Overall and past fights (right-click goes back)."
end

function meter:CreateWindow()
    if self.frame then return self.frame end
    local frame = CreateFrame("Frame", "AuroMeterFrame", UIParent)
    self.frame, self.rows = frame, {}
    engine.Appearance:SetOwner(frame, addonName)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta) meter:Scroll(-delta) end)
    frame:SetScript("OnShow", function() meter:Tick() end)
    frame:SetScript("OnHide", function() meter:HideBreakdown() end)
    frame:Hide()
    Skin:Flat(frame, "window", "border")

    local header = CreateFrame("Button", nil, frame)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    header:SetHeight(HEADER)
    header:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    header:RegisterForDrag("LeftButton")
    header:EnableMouseWheel(true)
    Skin:Flat(header, "panel", "border")
    header:SetScript("OnClick", function(_, button)
        if button == "LeftButton" and IsShiftKeyDown() then return meter:Report("") end
        meter:CycleMode(button == "RightButton" and -1 or 1)
    end)
    header:SetScript("OnMouseWheel", function(_, delta) meter:CycleMode(delta > 0 and -1 or 1) end)
    header:SetScript("OnDragStart", function()
        if not meter.unlocked then return end
        frame:StartMoving()
        meter.dragging = true
    end)
    header:SetScript("OnDragStop", function()
        if not meter.dragging then return end
        meter.dragging = nil
        frame:StopMovingOrSizing()
        meter:SavePosition()
    end)
    UI.Tooltip(header, "AuroMeter", headerHelp)
    self.header = header

    local segment = CreateFrame("Button", nil, header)
    segment:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, 0)
    segment:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    segment:SetWidth(SEGMENT_WIDTH)
    segment:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    segment:EnableMouseWheel(true)
    segment.text = UI.Text(segment, "", self.db.fontSize, "muted")
    segment.text:SetPoint("RIGHT", segment, "RIGHT", -PAD, 0)
    segment.text:SetPoint("LEFT", segment, "LEFT", 4, 0)
    segment.text:SetWordWrap(false)
    segment.text:SetJustifyH("RIGHT")
    segment:SetScript("OnClick", function(_, button)
        if not meter:Mode().threat then meter:StepSegment(button == "RightButton" and -1 or 1) end
    end)
    segment:SetScript("OnMouseWheel", function(_, delta)
        if not meter:Mode().threat then meter:StepSegment(delta > 0 and -1 or 1) end
    end)
    UI.Tooltip(segment, "Segment", segmentHelp)
    self.segment = segment

    self.title = UI.Text(header, "", self.db.fontSize, "accent")
    self.title:SetPoint("LEFT", header, "LEFT", PAD, 0)
    self.title:SetPoint("RIGHT", segment, "LEFT", -PAD, 0)
    self.title:SetWordWrap(false)

    self.empty = UI.Text(frame, "", self.db.fontSize, "muted")
    self.empty:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -(HEADER + PAD))
    self.empty:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)
    self.empty:SetWordWrap(true)

    local grip = UI.ResizeGrip(frame, function() meter:FinishSizing() end)
    grip:SetFrameLevel(frame:GetFrameLevel() + 10)
    grip:Hide()
    UI.Tooltip(grip, "Resize", "Drag to change the width and the number of bars.")
    self.grip = grip
    self:Layout()
    return frame
end

-- AuroBars' status bars (M7 step 3, answer 2): experience, reputation and
-- honor, stacked above the action bars in the Ever layout, or along AuroPanel's
-- edge while AuroPanel is on (PNL-09), and movable in the layout editor. The
-- values come from the engine's readers (Progress.lua), which AuroPanel shares.
-- Blizzard's status tracking bars stay parked while AuroBars holds the bars (in
-- Aurochs they would sit over bar 1 at the screen's bottom centre) and come back
-- when AuroBars lets go.
--
-- These are AuroUI's own frames, not secure: they update and move in combat.
local addonName, bars = ...
local engine = AuroEngine
local Progress, Skin, Media = engine.Progress, engine.Skin, engine.Media
local SafeNumber = engine.SafeNumber

local KINDS = { "xp", "reputation", "honor" } -- bottom to top
local LABELS = { xp = "Experience", reputation = "Reputation", honor = "Honor" }
local COLORS = {
    rested = { 0.25, 0.5, 1 },
    quest = { 1, 0.75, 0.2 },
    honor = { 1, 0.55, 0.1 },
}
bars.STATUS_TEXT = {
    { value = "hover", label = "On mouseover" },
    { value = "always", label = "Always" },
    { value = "never", label = "Never" },
}
bars.STATUS_FORMATS = {
    { value = "both", label = "1,234 / 5,000 (24.7%)" },
    { value = "value", label = "1,234 / 5,000" },
    { value = "percent", label = "24.7%" },
    { value = "remaining", label = "3,766 to go" },
}
bars.STATUS_PLACEMENT = {
    { value = "bars", label = "Above the action bars" },
    { value = "panel", label = "Along AuroPanel" },
}

-- Blizzard's size in Classic and Modern (Blizzard_StatusTrackingBar, Camelot
-- constants): rows 1192 wide and 17 high, stacked so their borders meet,
-- drawn as AuroUI's flat rows. In those layouts these bars always show: they
-- stand in for Blizzard's, which stay parked, and AuroPanel's strips stay off.
local LOOK = { width = 1192, height = 17, spacing = -1 }
bars.BLIZZARD_STATUS = LOOK

local holder, rows = nil, {}
local provider, providerKinds
local readings = {}
local hovered = false

local function config() return bars.db.status end
local function blizzardLook() return engine.Layout:IsBlizzard() end
local function statusOn() return config().enabled or blizzardLook() end
bars.StatusOn = function() return statusOn() end

-- PNL-09: in Aurochs the bars can run along AuroPanel's inner edge instead,
-- as EverBars' do. AuroBars publishes progressEdge; AuroPanel calls its
-- LayoutEdge in place of its own strips and counts the height in its inset.
local function onPanel()
    if blizzardLook() or not bars.active or bars.released then return false end
    local cfg = config()
    return cfg.enabled and cfg.placement == "panel" and engine.Layout:GetShared("panelEdge") ~= nil
end
bars.StatusOnPanel = function() return onPanel() end

local function read(kind)
    if kind == "xp" then return Progress:XP() end
    if kind == "reputation" then return Progress:Reputation() end
    -- Honor at the level cap only, as in EverBars.
    if kind == "honor" and Progress:AtMaxLevel() then return Progress:Honor() end
end

-- The bars that show now, bottom to top.
local function visible()
    local cfg, shown = config(), {}
    if not statusOn() then return shown end
    for _, kind in ipairs(KINDS) do
        if cfg[kind] and readings[kind] then shown[#shown + 1] = kind end
    end
    return shown
end
bars.VisibleStatus = function() return visible() end

function bars:StatusSize()
    local cfg = config()
    if blizzardLook() then
        local count = #visible()
        if count == 0 then return LOOK.width, 0 end
        return LOOK.width, count * LOOK.height + (count - 1) * LOOK.spacing
    end
    local width = SafeNumber(cfg.width, 0)
    if width <= 0 then
        width = self:Footprint("1")
        if width <= 0 then width = 12 * self.db.buttonSize + 11 * 4 end
    end
    local count = #visible()
    if count == 0 then return width, 0 end
    return width, count * cfg.height + (count - 1) * cfg.spacing
end

local function newRow(kind)
    local row = { kind = kind }
    local frame = CreateFrame("Frame", nil, holder)
    row.frame = frame
    Skin:Flat(frame, "surface", "border")
    -- Rested and quest experience show as lighter bars behind the fill.
    if kind == "xp" then
        row.rested = Media:CreateStatusBar(frame)
        row.quest = Media:CreateStatusBar(frame)
        row.rested:SetStatusBarColor(COLORS.rested[1], COLORS.rested[2], COLORS.rested[3], 0.45)
        row.quest:SetStatusBarColor(COLORS.quest[1], COLORS.quest[2], COLORS.quest[3], 0.5)
    end
    row.bar = Media:CreateStatusBar(frame)
    row.text = row.bar:CreateFontString(nil, "OVERLAY")
    Media:SetNumberFont(row.text, 10, "OUTLINE")
    row.text:SetPoint("CENTER", frame, "CENTER", 0, 0)
    row.flash = frame:CreateTexture(nil, "OVERLAY")
    row.flash:SetAllPoints(frame)
    row.flash:SetColorTexture(1, 1, 1, 0.6)
    row.flash:SetAlpha(0)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", function(self) bars:StatusHover(true, self, row) end)
    frame:SetScript("OnLeave", function() bars:StatusHover(false) end)
    rows[kind] = row
    return row
end

local function inner(bar, frame, px)
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", frame, "TOPLEFT", px, -px)
    bar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -px, px)
end

local function textFor(kind, data)
    local cfg = config()
    if cfg.text == "never" or (cfg.text == "hover" and not hovered) then return "" end
    local value = Progress:Format(data, cfg.format)
    if kind == "reputation" then return data.name .. ": " .. value end
    return value
end

local function fill(row)
    local data, kind = readings[row.kind], row.kind
    if not data then return end
    row.bar:SetMinMaxValues(0, data.max)
    row.bar:SetValue(data.current)
    if kind == "reputation" then
        row.bar:SetStatusBarColor(data.color[1], data.color[2], data.color[3], 1)
    else
        local color = kind == "xp" and Progress:XPColor(config().classColor) or COLORS[kind]
        row.bar:SetStatusBarColor(color[1], color[2], color[3], 1)
    end
    if row.rested then
        local cfg = config()
        row.rested:SetMinMaxValues(0, data.max)
        row.rested:SetValue(math.min(data.max, data.current + (cfg.rested and data.rested or 0)))
        row.quest:SetMinMaxValues(0, data.max)
        row.quest:SetValue(math.min(data.max, data.current + (cfg.questXP and data.quest or 0)))
    end
    row.text:SetText(textFor(kind, data))
end

-- Reads every bar and lays out the ones that show. own: AuroBars places them.
local function refresh()
    for _, kind in ipairs(KINDS) do readings[kind] = read(kind) end
end

local function draw()
    if not holder then return end
    if onPanel() then
        for _, kind in ipairs(visible()) do if rows[kind] then fill(rows[kind]) end end
        return
    end
    local cfg = config()
    local blizzard = blizzardLook()
    local width, height = bars:StatusSize()
    local rowHeight = blizzard and LOOK.height or cfg.height
    local spacing = blizzard and LOOK.spacing or cfg.spacing
    holder:SetSize(math.max(width, 1), math.max(height, 1))
    for _, row in pairs(rows) do row.frame:Hide() end
    local y = 0
    for _, kind in ipairs(visible()) do
        local row = rows[kind] or newRow(kind)
        local px = engine.Pixel:Px(1, row.frame)
        row.frame:SetParent(holder)
        row.frame:ClearAllPoints()
        row.frame:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, y)
        row.frame:SetSize(width, rowHeight)
        for _, bar in ipairs({ row.rested, row.quest, row.bar }) do inner(bar, row.frame, px) end
        row.frame:Show()
        fill(row)
        y = y + rowHeight + spacing
    end
end
bars.DrawStatus = function() draw() end

-- Lays the rows along the panel frame, nearest the panel first, outward from
-- its inner edge (below a top panel, above a bottom one). Returns their height.
local function layoutEdge(_, frame, edge, offset)
    for _, row in pairs(rows) do row.frame:Hide() end
    if not onPanel() then return 0 end
    local height, used = config().height, 0
    offset = offset or 0
    local top = edge == "TOP"
    for _, kind in ipairs(visible()) do
        local row = rows[kind] or newRow(kind)
        local px = engine.Pixel:Px(1, frame)
        row.frame:SetParent(frame)
        row.frame:ClearAllPoints()
        if top then
            row.frame:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -(offset + used))
            row.frame:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, -(offset + used))
        else
            row.frame:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, offset + used)
            row.frame:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, offset + used)
        end
        row.frame:SetHeight(height)
        for _, bar in ipairs({ row.rested, row.quest, row.bar }) do inner(bar, row.frame, px) end
        row.frame:Show()
        fill(row)
        used = used + height
    end
    return used
end

-- One provider per set of rows: a new table when the set changes, so the
-- shared value changes and AuroPanel lays its edge out again.
local function publishProvider()
    if not bars.handle then return end
    local value
    if onPanel() then
        local kinds = table.concat(visible(), ",")
        if not provider or providerKinds ~= kinds then
            provider, providerKinds = { replaces = true, LayoutEdge = layoutEdge }, kinds
        end
        value = provider
    end
    bars.handle:Publish("progressEdge", value)
end
bars.PublishStatusEdge = function() publishProvider() end
bars.StatusRows = function() return rows end

local function ensureHolder()
    if holder then return holder end
    holder = CreateFrame("Frame", "AuroBarsStatus", UIParent)
    holder:SetSize(1, 1)
    holder:SetClampedToScreen(true)
    holder:Hide()
    engine.Appearance:SetOwner(holder, addonName)
    return holder
end

-- Tooltip and text on hover.
function bars:StatusHover(on, frame, row)
    hovered = on
    if self.OnHover then self:OnHover("status", on) end
    for _, each in pairs(rows) do if each.frame:IsShown() then fill(each) end end
    if not (GameTooltip and GameTooltip.SetOwner) then return end
    if not on then
        GameTooltip:Hide()
        return
    end
    local data = row and readings[row.kind]
    if not data then return end
    local below = onPanel() and engine.Layout:GetShared("panelEdge") == "TOP"
    GameTooltip:SetOwner(frame, below and "ANCHOR_BOTTOM" or "ANCHOR_TOP")
    GameTooltip:ClearLines()
    if row.kind == "xp" then
        GameTooltip:AddLine("Level " .. data.level, 1, 1, 1)
        GameTooltip:AddLine(Progress:Format(data, "both"))
        GameTooltip:AddLine(Progress:Format(data, "remaining"))
        if data.rested > 0 then GameTooltip:AddLine("Rested: " .. Progress:Number(data.rested), 0.4, 0.6, 1) end
        if data.quest > 0 then GameTooltip:AddLine("Quests to hand in: " .. Progress:Number(data.quest), 1, 0.8, 0.3) end
    elseif row.kind == "reputation" then
        GameTooltip:AddLine(data.name, 1, 1, 1)
        GameTooltip:AddLine(data.standing, data.color[1], data.color[2], data.color[3])
        GameTooltip:AddLine(Progress:Format(data, "both"))
    else
        GameTooltip:AddLine("Honor level " .. data.level, 1, 1, 1)
        GameTooltip:AddLine(Progress:Format(data, "both"))
    end
    GameTooltip:Show()
end

-- A short white flash on the experience bar at a new level.
function bars:FlashStatus(kind)
    local row = rows[kind]
    if not (row and row.frame:IsShown()) then return end
    Progress:Flash(row.flash)
end

-- Events: new values redraw; a change in which bars show re-lays the stack.
function bars:OnStatusEvent(event, ...)
    if not (self.db and self.active) then return end
    local cfg = config()
    if event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then
        if cfg.autoWatch then
            local faction = Progress:FactionFromMessage(...)
            if faction then Progress:WatchFaction(faction) end
        end
        return
    end
    local before = #visible()
    refresh()
    if #visible() ~= before then
        self:Queue()
    else
        draw()
    end
    if event == "PLAYER_LEVEL_UP" then self:FlashStatus("xp") end
end

function bars:StatusEvents()
    local seen, events = {}, { "CHAT_MSG_COMBAT_FACTION_CHANGE" }
    for _, list in pairs(Progress.EVENTS) do
        for _, event in ipairs(list) do
            if not seen[event] then
                seen[event] = true
                events[#events + 1] = event
            end
        end
    end
    return events
end

bars:RegisterExtra("status", {
    label = "Status bars",
    frame = ensureHolder(),
    config = config,
    size = function() return bars:StatusSize() end,
    shown = function()
        if not statusOn() or onPanel() then return false end
        refresh()
        return #visible() > 0
    end,
    apply = function(own)
        -- Aurochs: parked whenever AuroBars holds the bars, shown or not. Classic and
        -- Modern: the bars stand in for Blizzard's, so parked only while they show.
        local holding
        if blizzardLook() then holding = own else holding = bars.active and not bars.released end
        if holding then bars.handle:HideBlizzard("status") else bars.handle:RestoreBlizzard("status") end
        if onPanel() then
            refresh()
            holder:Hide()
        elseif own then
            draw()
            holder:Show()
        else
            holder:Hide()
        end
        publishProvider()
    end,
})

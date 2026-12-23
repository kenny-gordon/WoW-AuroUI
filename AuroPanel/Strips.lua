-- AuroPanel's progress bars (PNL-08): experience, reputation and honor,
-- thin bars stacked on the panel's inner edge (below a top panel, above a
-- bottom one). The values come from the engine's readers (Progress.lua), the
-- same AuroBars uses for its progress bars above the action bars. The panel
-- controls the bars it shows: while any is turned on it publishes
-- panelProgress and AuroBars' bars step aside, so the two never double up.
-- Their height is part of the panel's reserved space.
local _, panel = ...
local engine = AuroEngine
local Progress, Skin, Media, Pixel = engine.Progress, engine.Skin, engine.Media, engine.Pixel

local KINDS = { "xp", "reputation", "honor" } -- nearest the panel first
local SETTING = { xp = "stripXP", reputation = "stripReputation", honor = "stripHonor" }
local LABEL = { xp = "Experience", reputation = "Reputation", honor = "Honor" }
local COLORS = { rested = { 0.25, 0.5, 1 }, quest = { 1, 0.75, 0.2 }, honor = { 1, 0.55, 0.1 } }

local strips, readings = {}, {}
local hovered

local function read(kind)
    if kind == "xp" then return Progress:XP() end
    if kind == "reputation" then return Progress:Reputation() end
    if kind == "honor" and (not panel.db.honorMaxLevelOnly or Progress:AtMaxLevel()) then return Progress:Honor() end
end

local function text(kind, data)
    local db = panel.db
    if db.stripText == "never" or (db.stripText == "hover" and hovered ~= kind) then return "" end
    local value = Progress:Format(data, db.stripFormat)
    if kind == "reputation" then return data.name .. ": " .. value end
    return value
end

-- The numbers use the readouts' font and size, as large as the bar's height
-- allows. A soft shadow keeps the letters clean; only a bright fill (some class
-- and faction colors), where white would wash out, gets an outline.
local BRIGHT = 0.35 -- white on a brighter fill has a contrast under 2.7:1
local function styleText(strip, color)
    local size = math.max(8, math.min(panel.db.fontSize, panel.db.stripHeight - 4))
    local flags = Media:RelativeLuminance(color[1], color[2], color[3]) > BRIGHT and "OUTLINE" or ""
    if strip.textSize == size and strip.textFlags == flags then return end
    strip.textSize, strip.textFlags = size, flags
    Media:SetFont(strip.text, size, flags)
end

local function newStrip(kind)
    local strip = { kind = kind }
    local frame = CreateFrame("Frame", nil, panel.frame)
    strip.frame = frame
    Skin:Flat(frame, "surface", "border")
    if kind == "xp" then
        strip.rested = Media:CreateStatusBar(frame)
        strip.quest = Media:CreateStatusBar(frame)
        strip.rested:SetStatusBarColor(COLORS.rested[1], COLORS.rested[2], COLORS.rested[3], 0.45)
        strip.quest:SetStatusBarColor(COLORS.quest[1], COLORS.quest[2], COLORS.quest[3], 0.5)
    end
    strip.bar = Media:CreateStatusBar(frame)
    strip.text = strip.bar:CreateFontString(nil, "OVERLAY")
    Media:SetFont(strip.text, Media.type.small)
    strip.text:SetPoint("CENTER", frame, "CENTER", 0, 0)
    strip.flash = frame:CreateTexture(nil, "OVERLAY")
    strip.flash:SetAllPoints(frame)
    strip.flash:SetColorTexture(1, 1, 1, 0.6)
    strip.flash:SetAlpha(0)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", function(self) panel:StripHover(kind, self) end)
    frame:SetScript("OnLeave", function() panel:StripHover(nil) end)
    strips[kind] = strip
    return strip
end

local function fill(strip)
    local data, kind = readings[strip.kind], strip.kind
    if not data then return end
    strip.bar:SetMinMaxValues(0, data.max)
    strip.bar:SetValue(data.current)
    local color = kind == "reputation" and data.color
        or kind == "xp" and Progress:XPColor(panel.db.stripClassColor) or COLORS[kind]
    strip.bar:SetStatusBarColor(color[1], color[2], color[3], 1)
    styleText(strip, color)
    if strip.rested then
        local db = panel.db
        strip.rested:SetMinMaxValues(0, data.max)
        strip.rested:SetValue(math.min(data.max, data.current + (db.stripRested and data.rested or 0)))
        strip.quest:SetMinMaxValues(0, data.max)
        strip.quest:SetValue(math.min(data.max, data.current + (db.stripQuestXP and data.quest or 0)))
    end
    strip.text:SetText(text(kind, data))
end

-- Whether the panel shows progress bars at all: on, in Aurochs, with one
-- turned on. None in Classic and Modern: AuroBars' bars sit in Blizzard's
-- place above bar 1 there.
function panel:ProgressOn()
    if not (self.db and self.active) or engine.Layout:IsBlizzard() then return false end
    for _, kind in ipairs(KINDS) do
        if self.db[SETTING[kind]] then return true end
    end
    return false
end

-- The strips that show now, nearest the panel first.
function panel:VisibleStrips()
    local shown = {}
    if not self:ProgressOn() then return shown end
    for _, kind in ipairs(KINDS) do
        if self.db[SETTING[kind]] and readings[kind] then shown[#shown + 1] = kind end
    end
    return shown
end

-- Reads every strip that is turned on. Returns whether the visible set changed.
function panel:ReadStrips()
    local before = table.concat(self:VisibleStrips(), ",")
    for _, kind in ipairs(KINDS) do
        local ok, data = false, nil
        if self.active and self.db[SETTING[kind]] then ok, data = pcall(read, kind) end
        if self.active and self.db[SETTING[kind]] and not ok then
            self:Report({ id = SETTING[kind], label = LABEL[kind] }, "value", data)
            data = nil
        end
        readings[kind] = ok and data or nil
    end
    return table.concat(self:VisibleStrips(), ",") ~= before
end

-- Blizzard's status bars stay hidden while a strip shows the same progress, so the
-- two never double up. The engine's Cleaner counts each owner, so AuroBars hiding
-- them too is fine.
local function blizzardStatus(hide)
    local handle = panel.handle
    if not handle then return end
    if hide then handle:HideBlizzard("status") else handle:RestoreBlizzard("status") end
end

-- Places the strips outward from the panel's inner edge; returns their height.
function panel:LayoutStrips()
    for _, strip in pairs(strips) do strip.frame:Hide() end
    self.handle:Publish("panelProgress", self:ProgressOn() or nil)
    local shown = self:VisibleStrips()
    blizzardStatus(#shown > 0)
    if #shown == 0 then return 0 end
    local top, height = self:Edge() == "TOP", self.db.stripHeight
    local px = Pixel:Px(1, self.frame)
    local offset = 0
    for _, kind in ipairs(shown) do
        local strip = strips[kind] or newStrip(kind)
        local frame = strip.frame
        frame:ClearAllPoints()
        if top then
            frame:SetPoint("TOPLEFT", self.frame, "BOTTOMLEFT", 0, -offset)
            frame:SetPoint("TOPRIGHT", self.frame, "BOTTOMRIGHT", 0, -offset)
        else
            frame:SetPoint("BOTTOMLEFT", self.frame, "TOPLEFT", 0, offset)
            frame:SetPoint("BOTTOMRIGHT", self.frame, "TOPRIGHT", 0, offset)
        end
        frame:SetHeight(height)
        for _, bar in ipairs({ strip.bar, strip.rested, strip.quest }) do
            bar:ClearAllPoints()
            bar:SetPoint("TOPLEFT", frame, "TOPLEFT", px, -px)
            bar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -px, px)
        end
        frame:Show()
        fill(strip)
        offset = offset + height
    end
    return offset
end

function panel:DrawStrips()
    for _, kind in ipairs(self:VisibleStrips()) do
        if strips[kind] then fill(strips[kind]) end
    end
end

function panel:StripHover(kind, frame)
    hovered = kind
    self:DrawStrips()
    if not kind then
        local owner = GameTooltip:GetOwner()
        for _, strip in pairs(strips) do
            if owner == strip.frame then GameTooltip:Hide() end
        end
        return
    end
    local data = readings[kind]
    if not (data and self.db.stripTooltip) then return end
    GameTooltip:SetOwner(frame, self:TooltipAnchor())
    GameTooltip:ClearLines()
    Progress:Tooltip(GameTooltip, data)
    GameTooltip:Show()
end

function panel:HideStrips()
    blizzardStatus(false)
    if self.handle then self.handle:Publish("panelProgress", nil) end
    for _, strip in pairs(strips) do
        if GameTooltip:GetOwner() == strip.frame then GameTooltip:Hide() end
        strip.frame:Hide()
    end
    hovered = nil
end

-- Events that change a strip.
function panel.StripEvents()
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

function panel:OnStripEvent(event, ...)
    if not self.active then return end
    if event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then
        if self.db.stripReputation and self.db.stripAutoWatch then
            local faction = Progress:FactionFromMessage(...)
            if faction then Progress:WatchFaction(faction) end
        end
        return
    end
    if self:ReadStrips() then self:Layout() else self:DrawStrips() end
    -- A short flash on the experience strip at a new level (PNL-10).
    local xp = strips.xp
    if event == "PLAYER_LEVEL_UP" and xp and xp.frame:IsShown() then Progress:Flash(xp.flash) end
end
panel.StripFrames = function() return strips end

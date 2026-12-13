-- AuroTips: GameTooltip's health bar (EverTips' design). The bar stays
-- Blizzard's: AuroTips gives it the suite's bar texture, a flat frame flush
-- under the tooltip whose edges follow the tooltip's border, the class or
-- reaction color, and optional health text. The text uses the engine's value
-- text, so restricted health still shows, as on the unit frames. Blizzard's
-- look (texture, color, anchors, size) is recorded first and comes back live.
local _, tips = ...
local engine = AuroEngine
local unpack = unpack or table.unpack
local IsSecret = engine.IsSecret
local Skin, UnitFrame = engine.Skin, engine.UnitFrame

local health -- { bar, alpha, height, color, texture, points, text, frame, colored, coloring, laidOut }
tips.healthState = function() return health end

local BAR_GAP = 2

local function forbidden(frame)
    return type(frame) ~= "table" or not frame.IsForbidden or frame:IsForbidden()
end

local function shownUnit()
    if not tips:ContentActive(GameTooltip) then return end
    return (tips:GetTooltipUnit(GameTooltip))
end

-- The unit color while "Class or reaction" is chosen; Blizzard's otherwise.
local function colorBar(unit)
    local bar = health.bar
    if tips.active and tips.db.healthBarColor == "unit" and unit then
        local r, g, b = tips:UnitColor(unit)
        if r then
            health.coloring = true
            bar:SetStatusBarColor(r, g, b)
            health.coloring = false
            health.colored = { r, g, b }
            return
        end
    end
    if health.colored then
        health.colored = nil
        health.coloring = true
        bar:SetStatusBarColor(unpack(health.color))
        health.coloring = false
    end
end

function tips:ClearHealthText()
    if health and health.text then health.text:SetText("") end
end

function tips:UpdateHealth()
    if not (health and self.db) then return end
    local bar, db = health.bar, self.db
    if forbidden(bar) then return end
    health.text:SetText("")
    if not self.active then
        bar:SetAlpha(health.alpha)
        bar:SetHeight(health.height)
        colorBar(nil)
        return
    end
    bar:SetAlpha(db.showHealthBar and health.alpha or 0)
    bar:SetHeight(db.healthFormat ~= "none" and db.healthBarHeight or health.height)
    if not db.showHealthBar then return end
    local unit = shownUnit()
    colorBar(unit)
    if not unit or db.healthFormat == "none" then return end
    health.text:SetTextColor(1, 1, 1, 1)
    UnitFrame:SetValueText(health.text, unit, false, db.healthFormat, db.numberStyle)
end

-- The frame continues the tooltip's border color (class, reaction, quality).
function tips:PaintHealthBorder(color)
    if not (health and health.frame) then return end
    if color then
        Skin:SetBorderColor(health.frame, color[1], color[2], color[3], 1)
    else
        Skin:SetBorderColor(health.frame, nil)
    end
end

-- Blizzard insets the bar from its stone border. Under the flat skin that
-- reads as an indent, so the bar spans the tooltip's width inside its own
-- 1 px frame, a small gap below. Native anchors come back with the skin off.
local function layout(on)
    local bar, tt = health.bar, GameTooltip
    if forbidden(bar) then return end
    if not health.points then
        health.points = {}
        for i = 1, bar:GetNumPoints() do health.points[i] = { bar:GetPoint(i) } end
    end
    if not on then
        if health.frame then
            Skin:SetSurfaceShown(health.frame, false)
            health.frame:Hide()
        end
        if health.laidOut then
            health.laidOut = false
            health.laying = true
            bar:ClearAllPoints()
            for _, point in ipairs(health.points) do bar:SetPoint(unpack(point)) end
            health.laying = false
        end
        return
    end
    local px = engine.Pixel:Px(1, bar)
    local top = -(engine.Pixel:Px(BAR_GAP, bar) + px)
    health.laying = true
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", tt, "BOTTOMLEFT", px, top)
    bar:SetPoint("TOPRIGHT", tt, "BOTTOMRIGHT", -px, top)
    health.laying = false
    health.laidOut = true
    -- A child one level under the bar, so the fill draws above the frame.
    local frame = health.frame
    if not frame then
        frame = CreateFrame("Frame", nil, bar)
        engine.Appearance:SetOwner(frame, "AuroTips")
        health.frame = frame
    end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", bar, "TOPLEFT", -px, px)
    frame:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", px, -px)
    frame:SetFrameLevel(math.max(0, bar:GetFrameLevel() - 1))
    Skin:Flat(frame, "window", "border")
    Skin:SetFillAlpha(frame, tips.db.opaque and 1 or nil)
    Skin:SetSurfaceShown(frame, true)
    frame:Show()
    local s = tips.tooltipState[tt]
    tips:PaintHealthBorder(s and s.border)
end

local function setup()
    if health then return true end
    local bar = _G.GameTooltipStatusBar
    if forbidden(bar) or type(bar.GetStatusBarColor) ~= "function" then return false end
    local fill = bar:GetStatusBarTexture()
    health = {
        bar = bar, alpha = bar:GetAlpha(), height = bar:GetHeight(),
        color = { bar:GetStatusBarColor() }, texture = fill and fill.GetTexture and fill:GetTexture() or false,
        colored = false, coloring = false, laidOut = false, laying = false, frame = false,
    }
    if #health.color == 0 then health.color = { 0, 1, 0 } end
    local text = bar:CreateFontString(nil, "OVERLAY")
    text:SetAllPoints(bar)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    health.text = text
    local function update() if tips.active then tips:UpdateHealth() end end
    bar:HookScript("OnValueChanged", update)
    bar:HookScript("OnShow", update)
    hooksecurefunc(bar, "SetMinMaxValues", update)
    if type(GameTooltip.SetUnit) == "function" then hooksecurefunc(GameTooltip, "SetUnit", update) end
    -- Blizzard recolors the bar on unit changes: that is the new native
    -- color, and the unit color goes on again. AuroTips' own calls (and
    -- re-sets of its color) are not native colors.
    hooksecurefunc(bar, "SetStatusBarColor", function(_, r, g, b, a)
        if health.coloring or IsSecret(r) or IsSecret(g) or IsSecret(b) or type(r) ~= "number" then return end
        local applied = health.colored
        if applied and math.abs(r - applied[1]) < 0.01 and math.abs(g - applied[2]) < 0.01
            and math.abs(b - applied[3]) < 0.01 then return end
        health.color = { r, g, b, a }
        if applied then
            health.colored = nil
            colorBar(shownUnit())
        end
    end)
    -- The tooltip scale changes the pixel size, and Blizzard may anchor the
    -- bar again: the flush layout follows.
    local function relayout()
        if tips.active and health.laidOut and not health.laying then layout(true) end
    end
    bar:HookScript("OnShow", relayout)
    hooksecurefunc(bar, "SetPoint", relayout)
    return true
end

function tips:ApplyHealth()
    if not health and not (self.active and setup()) then return end
    local bar = health.bar
    if forbidden(bar) then return end
    if self.active then
        engine.Media:StyleStatusBar(bar)
        UnitFrame:SetTextStyle(health.text, self.db.smallSize, self.db.textStyle)
    else
        engine.Media:Untrack(bar)
        engine.Media:Untrack(health.text)
        if health.texture then pcall(bar.SetStatusBarTexture, bar, health.texture) end
        colorBar(nil)
    end
    layout(self.active)
    self:UpdateHealth()
end

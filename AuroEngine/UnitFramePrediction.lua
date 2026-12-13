-- Health prediction (M5b), a part of the engine builder: incoming heals,
-- damage absorbs, heal absorbs and temporary maximum-health loss, as flat
-- overlays clipped to the health bar. Restricted amounts go to the overlay
-- bars as they are; the client's heal prediction calculator clamps them,
-- with readable arithmetic as the fallback where it is missing.
local _, engine = ...
local UnitFrame = engine.UnitFrame
local isSecret, SafeNumber = engine.IsSecret, engine.SafeNumber
local Media = engine.Media

local COLORS = {
    incoming = { 0.25, 0.8, 0.5, 0.65 },
    absorbs = { 0.65, 0.85, 1, 0.65 },
    healAbsorbs = { 0.65, 0.15, 0.25, 0.8 },
    maxHealthLoss = { 0.45, 0.25, 0.2, 0.9 },
}
local OPTIONS = { incoming = "predictIncoming", absorbs = "predictAbsorbs", healAbsorbs = "predictHealAbsorbs",
    maxHealthLoss = "predictMaxLoss" }

local function option(frame, key) return UnitFrame:Option(frame, key) end
local function wanted(frame, key) return option(frame, "showPrediction") and option(frame, OPTIONS[key]) end

local function build(frame)
    local layer = CreateFrame("Frame", nil, frame.health)
    layer:SetAllPoints(frame.health)
    if layer.SetClipsChildren then layer:SetClipsChildren(true) end
    layer:SetFrameLevel(frame.health:GetFrameLevel() + 1)
    for key, color in pairs(COLORS) do
        local bar = Media:CreateStatusBar(key == "maxHealthLoss" and frame or layer)
        bar:SetStatusBarColor(color[1], color[2], color[3], color[4])
        bar:SetFrameLevel(layer:GetFrameLevel())
        if key ~= "incoming" and bar.SetReverseFill then bar:SetReverseFill(true) end
        bar:Hide()
        layer[key] = bar
    end
    frame.prediction = layer
end

-- Lost maximum health narrows the health bar from the right; the loss bar fills the gap.
local function setLoss(frame, loss)
    local state = frame.auro
    if state.appliedLoss == loss and state.appliedLossWidth == state.healthWidth then return end
    state.appliedLoss, state.appliedLossWidth = loss, state.healthWidth
    frame.health:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -state.healthRight - state.healthWidth * loss,
        state.healthBottom)
    local layer = frame.prediction
    for key in pairs(COLORS) do
        if key ~= "maxHealthLoss" then layer[key]:SetWidth(state.healthWidth * (1 - loss)) end
    end
end

function UnitFrame:ClearPrediction(frame)
    local layer = frame.prediction
    if not layer then return end
    setLoss(frame, 0)
    for key in pairs(COLORS) do
        layer[key]:SetValue(0)
        layer[key]:Hide()
    end
end

local function configure(frame)
    if not option(frame, "showPrediction") then
        if frame.prediction then UnitFrame:ClearPrediction(frame) end
        return
    end
    if not frame.prediction then build(frame) end
    local layer, state = frame.prediction, frame.auro
    local width, height = state.healthWidth, state.healthHeight
    local fill = frame.health.GetStatusBarTexture and frame.health:GetStatusBarTexture() or nil
    for key in pairs(COLORS) do
        local bar = layer[key]
        bar:ClearAllPoints()
        bar:SetSize(width, key == "absorbs" and math.min(height, 3) or height)
        if key == "maxHealthLoss" then
            bar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -state.healthRight, state.healthBottom)
        elseif key == "healAbsorbs" then
            bar:SetPoint("RIGHT", fill or frame.health, fill and "RIGHT" or "LEFT", 0, 0)
        elseif key == "absorbs" then
            bar:SetPoint("TOPRIGHT", frame.health, "TOPRIGHT", 0, 0)
        else
            bar:SetPoint("LEFT", fill or frame.health, fill and "RIGHT" or "LEFT", 0, 0)
        end
    end
    state.appliedLoss = nil
    UnitFrame:ClearPrediction(frame)
end

-- Lays the overlays out again after the health bar's geometry changed, for
-- frames the builder does not configure (AuroPlates' overlays). The frame
-- carries the same frame.auro geometry: healthWidth, healthHeight,
-- healthRight and healthBottom.
function UnitFrame:ConfigurePrediction(frame) configure(frame) end

-- Readable values (out of combat on Forever): heals fill only missing health,
-- heal absorbs eat into heals first, absorbs never exceed the maximum.
local function readable(unit)
    local ok, health, maximum = pcall(function() return UnitHealth(unit), UnitHealthMax(unit) end)
    health, maximum = ok and SafeNumber(health), ok and SafeNumber(maximum)
    if not health or not maximum then return end
    local values = {}
    for _, entry in ipairs({ { "incoming", "UnitGetIncomingHeals" }, { "absorbs", "UnitGetTotalAbsorbs" },
        { "healAbsorbs", "UnitGetTotalHealAbsorbs" } }) do
        local key, api = entry[1], _G[entry[2]]
        if type(api) ~= "function" then return end
        local fine, value = pcall(api, unit)
        if not fine or isSecret(value) then return end
        values[key] = math.max(0, SafeNumber(value, 0))
    end
    local incoming = math.min(math.max(0, maximum - health), math.max(0, values.incoming - values.healAbsorbs))
    local absorbs = math.min(maximum, values.absorbs)
    local healAbsorbs = math.min(health, math.max(0, values.healAbsorbs - values.incoming))
    return maximum, incoming, absorbs, healAbsorbs
end

local calculators = setmetatable({}, { __mode = "k" })   -- frame -> calculator or false
local function calculator(frame)
    if calculators[frame] ~= nil then return calculators[frame] end
    calculators[frame] = false
    if type(CreateUnitHealPredictionCalculator) ~= "function" or type(UnitGetDetailedHealPrediction) ~= "function" then
        return false
    end
    local heal = Enum and Enum.UnitIncomingHealClampMode and Enum.UnitIncomingHealClampMode.MissingHealth
    local absorb = Enum and Enum.UnitDamageAbsorbClampMode and Enum.UnitDamageAbsorbClampMode.MaximumHealth
    if heal == nil or absorb == nil then return false end
    local ok, made = pcall(function()
        local calc = CreateUnitHealPredictionCalculator()
        calc:SetIncomingHealClampMode(heal)
        calc:SetDamageAbsorbClampMode(absorb)
        return calc
    end)
    if ok and made then calculators[frame] = made end
    return calculators[frame]
end

local function amounts(frame)
    local calc = calculator(frame)
    if not calc then return readable(frame.unit) end
    local ok, maximum, incoming, absorbs, healAbsorbs = pcall(function()
        UnitGetDetailedHealPrediction(frame.unit, "player", calc)
        return calc:GetMaximumHealth(), calc:GetIncomingHeals(), calc:GetDamageAbsorbs(), calc:GetHealAbsorbs()
    end)
    if ok then return maximum, incoming, absorbs, healAbsorbs end
end

local function paint(bar, maximum, amount, enabled)
    if not enabled then bar:SetValue(0); bar:Hide(); return true end
    local ok = pcall(function()
        bar:SetMinMaxValues(0, maximum)
        bar:SetValue(amount)
    end)
    bar:SetShown(ok)
    return ok
end

function UnitFrame:UpdatePrediction(frame)
    local layer = frame.prediction
    if not layer or not option(frame, "showPrediction") then return end
    local loss = 0
    if wanted(frame, "maxHealthLoss") and type(GetUnitTotalModifiedMaxHealthPercent) == "function" then
        local ok, value = pcall(GetUnitTotalModifiedMaxHealthPercent, frame.unit)
        value = ok and SafeNumber(value)
        if value then loss = math.max(0, math.min(1, value)) end
    end
    setLoss(frame, loss)
    paint(layer.maxHealthLoss, 1, loss, wanted(frame, "maxHealthLoss") and loss > 0)
    local maximum, incoming, absorbs, healAbsorbs = amounts(frame)
    if not isSecret(maximum) and maximum == nil then
        for _, key in ipairs({ "incoming", "absorbs", "healAbsorbs" }) do paint(layer[key], 1, 0, false) end
        self:Warn(frame, "prediction", "Health prediction is unavailable")
        return
    end
    local ok = paint(layer.incoming, maximum, incoming, wanted(frame, "incoming"))
    ok = paint(layer.absorbs, maximum, absorbs, wanted(frame, "absorbs")) and ok
    ok = paint(layer.healAbsorbs, maximum, healAbsorbs, wanted(frame, "healAbsorbs")) and ok
    if ok then self:Recovered(frame, "prediction") else self:Warn(frame, "prediction", "Health prediction cannot be drawn") end
end

local function update(frame) UnitFrame:UpdatePrediction(frame) end

UnitFrame:AddPart({
    defaults = { showPrediction = false, predictIncoming = true, predictAbsorbs = true, predictHealAbsorbs = true,
        predictMaxLoss = true },
    configure = configure,
    update = update,
    clear = function(frame) UnitFrame:ClearPrediction(frame) end,
    unitEvents = {
        UNIT_HEALTH = update, UNIT_MAXHEALTH = update, UNIT_HEAL_PREDICTION = update,
        UNIT_ABSORB_AMOUNT_CHANGED = update, UNIT_HEAL_ABSORB_AMOUNT_CHANGED = update,
        UNIT_MAX_HEALTH_MODIFIERS_CHANGED = update,
    },
})

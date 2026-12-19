-- HoT and DoT estimates (FRM-15b), a part of the engine builder: the healing
-- your own heals over time will still do on a unit, after its incoming heals,
-- and the damage your own damage over time will still do, over the health
-- bar. Both are off by default. The client gives no such amounts, so they
-- are estimated from the spell's English description, read once per spell
-- id and cached. A restricted aura, spell id or time is skipped, never
-- compared or calculated; without readable auras nothing is shown. Repaints
-- are throttled to one every half second, plus aura and unit changes.
local _, engine = ...
local UnitFrame = engine.UnitFrame
local isSecret, SafeNumber, CanAccessTable = engine.IsSecret, engine.SafeNumber, engine.CanAccessTable
local Media = engine.Media

local INTERVAL = 0.5   -- seconds between repaints
local TRIES = 3        -- empty descriptions (not loaded yet) before a spell is given up
local MAX_AURAS = 40
local MAX_LEFT = 60    -- longer effects (hour-long buffs) are not heals or damage over time
local ENGLISH = { enUS = true, enGB = true }
local KINDS = {
    hots = { option = "estimateHots", filter = "HELPFUL|PLAYER", word = "heals", color = { 0.3, 0.9, 0.75, 0.65 } },
    dots = { option = "estimateDots", filter = "HARMFUL|PLAYER", word = "damage", color = { 1, 0.78, 0.08, 0.9 } },
}

-- spells: spell id -> parsed entry, or false when its text gives none.
local Estimates = { spells = {}, tries = {}, tracked = {} }
UnitFrame.Estimates = Estimates
local layers = setmetatable({}, { __mode = "k" })   -- frame -> its overlay layer

local function option(frame, key) return UnitFrame:Option(frame, key) end
local function wanted(frame) return option(frame, "estimateHots") or option(frame, "estimateDots") end
local function number(text) return tonumber((text:gsub(",", ""))) end

-- Reads a periodic line from English spell text, as { tick, period, ticks,
-- heals, damage } or nil:
--   "Heals 20 every 3 sec for 12 sec." -> 20 a tick, every 3 seconds;
--   "Heals the target for 32 over 12 sec." -> 8 a tick, 4 ticks of 3 seconds.
function Estimates.Parse(text)
    if isSecret(text) or type(text) ~= "string" then return nil end
    local lower = text:lower()
    local entry
    local before, period = lower:match("^(.-)every%s+(%d+%.?%d*)%s*sec")
    if before then
        local amount
        for found in before:gmatch("%d[%d,]*") do amount = found end
        amount, period = amount and number(amount), tonumber(period)
        if amount and amount > 0 and period and period > 0 then entry = { tick = amount, period = period } end
    end
    if not entry then
        local total, over = lower:match("(%d[%d,]*)%D-over%s+(%d+%.?%d*)%s*sec")
        total, over = total and number(total), tonumber(over)
        if total and total > 0 and over and over > 0 then
            -- Periodic effects tick every 3 seconds.
            local ticks = math.max(1, math.floor(over / 3 + 0.5))
            entry = { tick = total / ticks, period = over / ticks, ticks = ticks }
        end
    end
    if not entry then return nil end
    entry.heals = lower:find("heal", 1, true) ~= nil
    entry.damage = lower:find("damage", 1, true) ~= nil
    return entry
end

local function describe(id)
    local api = type(C_Spell) == "table" and C_Spell.GetSpellDescription or GetSpellDescription
    if type(api) ~= "function" then return nil end
    local ok, text = pcall(api, id)
    if ok and not isSecret(text) and type(text) == "string" and text ~= "" then return text end
end

-- The parsed entry for a spell id: the text is read and parsed once.
function Estimates:Spell(id)
    local known = self.spells[id]
    if known ~= nil then return known or nil end
    local text = describe(id)
    if not text then
        local tries = (self.tries[id] or 0) + 1
        self.tries[id] = tries
        if tries >= TRIES then self.spells[id] = false end
        return nil
    end
    self.tries[id] = nil
    local entry = self.Parse(text)
    self.spells[id] = entry or false
    return entry
end

local function english()
    if type(GetLocale) ~= "function" then return false end
    local ok, locale = pcall(GetLocale)
    return ok and not isSecret(locale) and ENGLISH[locale] == true
end

local function aurasReadable()
    return type(C_UnitAuras) == "table" and type(C_UnitAuras.GetAuraDataByIndex) == "function"
end

-- The unit's effects of one kind that you cast, as { entry, expires }; only readable values.
local function scan(frame, kind)
    local list = {}
    for index = 1, MAX_AURAS do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, frame.unit, index, kind.filter)
        if not ok or (not isSecret(aura) and aura == nil) then break end
        if CanAccessTable(aura) then
            local id, expires = aura.spellId, aura.expirationTime
            if not isSecret(id) and type(id) == "number" and not isSecret(expires) and type(expires) == "number"
                and expires > 0 then
                local entry = Estimates:Spell(id)
                if entry and entry[kind.word] then list[#list + 1] = { entry = entry, expires = expires } end
            end
        end
    end
    return list
end

-- What the effects will still do: whole ticks left, as the client applies them.
local function amount(list, now)
    local sum = 0
    for _, effect in ipairs(list) do
        local entry, left = effect.entry, effect.expires - now
        if left > 0 and left <= MAX_LEFT then
            local ticks = math.ceil(left / entry.period - 0.001)
            if entry.ticks then ticks = math.min(ticks, entry.ticks) end
            sum = sum + entry.tick * ticks
        end
    end
    return sum
end

local function build(frame)
    local layer = CreateFrame("Frame", nil, frame.health)
    layer:SetAllPoints(frame.health)
    if layer.SetClipsChildren then layer:SetClipsChildren(true) end
    layer:SetFrameLevel(frame.health:GetFrameLevel() + 2)
    for key, kind in pairs(KINDS) do
        local bar = Media:CreateStatusBar(layer)
        bar:SetStatusBarColor(kind.color[1], kind.color[2], kind.color[3], kind.color[4])
        bar:SetFrameLevel(layer:GetFrameLevel())
        if key == "dots" and bar.SetReverseFill then bar:SetReverseFill(true) end
        bar:Hide()
        layer[key] = bar
    end
    frame.estimates, layers[frame] = layer, layer
end

local function hide(layer)
    for key in pairs(KINDS) do
        layer[key]:SetValue(0)
        layer[key]:Hide()
    end
end

-- Heals over time follow the incoming heals (or the health); damage over time
-- eats back from the health's end along the lower half. The layer clips both.
local function place(frame, key, bar)
    local state = frame.auro
    local width = state.healthWidth * (1 - (SafeNumber(state.appliedLoss) or 0))
    local fill = frame.health.GetStatusBarTexture and frame.health:GetStatusBarTexture() or nil
    bar:ClearAllPoints()
    if key == "hots" then
        local incoming = type(frame.prediction) == "table" and frame.prediction.incoming
        local edge = fill
        if incoming and incoming:IsShown() and incoming.GetStatusBarTexture then
            edge = incoming:GetStatusBarTexture() or fill
        end
        bar:SetSize(width, state.healthHeight)
        bar:SetPoint("LEFT", edge or frame.health, edge and "RIGHT" or "LEFT", 0, 0)
    else
        bar:SetSize(width, math.max(1, state.healthHeight / 2))
        bar:SetPoint("BOTTOMRIGHT", fill or frame.health, fill and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, 0)
    end
end

-- rescan: read the unit's auras now (else only when they changed).
function UnitFrame:UpdateEstimates(frame, rescan)
    local layer, own = layers[frame], frame.auro.estimates
    if not layer or not own then return end
    if not english() then
        hide(layer)
        self:Warn(frame, "estimates", "HoT and DoT estimates need an English client")
        return
    end
    if not aurasReadable() then
        hide(layer)
        self:Warn(frame, "estimates", "HoT and DoT estimates cannot read auras")
        return
    end
    if rescan or own.dirty then
        own.dirty = false
        for key, kind in pairs(KINDS) do own[key] = option(frame, kind.option) and scan(frame, kind) or nil end
    end
    local now = GetTime()
    local ok, maximum = pcall(UnitHealthMax, frame.unit)
    for key in pairs(KINDS) do
        local bar = layer[key]
        local value = ok and own[key] and amount(own[key], now) or 0
        -- A restricted maximum goes to the bar as it is.
        if value > 0 and (isSecret(maximum) or maximum ~= nil) then
            place(frame, key, bar)
            local fine = pcall(function()
                bar:SetMinMaxValues(0, maximum)
                bar:SetValue(value)
            end)
            bar:SetShown(fine)
        else
            bar:SetValue(0)
            bar:Hide()
        end
    end
end

local driver = CreateFrame("Frame")
Estimates.driver = driver
local elapsed = 0
local function tick(_, delta)
    elapsed = elapsed + delta
    if elapsed < INTERVAL then return end
    elapsed = 0
    for frame in pairs(Estimates.tracked) do
        if frame:IsShown() then UnitFrame:UpdateEstimates(frame) end
    end
end

local function track(frame, on)
    Estimates.tracked[frame] = on or nil
    driver:SetScript("OnUpdate", next(Estimates.tracked) and tick or nil)
end

local function configure(frame)
    if not wanted(frame) then
        track(frame, false)
        if layers[frame] then hide(layers[frame]) end
        frame.auro.estimates = nil
        return
    end
    if not layers[frame] then build(frame) end
    frame.auro.estimates = { dirty = true }
    track(frame, true)
end

local function clear(frame)
    local own = frame.auro.estimates
    if own then own.hots, own.dots, own.dirty = nil, nil, true end
    if layers[frame] then hide(layers[frame]) end
end

UnitFrame:AddPart({
    defaults = { estimateHots = false, estimateDots = false },
    configure = configure,
    update = function(frame) UnitFrame:UpdateEstimates(frame, true) end,
    clear = clear,
    unitEvents = {
        UNIT_AURA = function(frame)
            local own = frame.auro.estimates
            if own then own.dirty = true end
        end,
    },
})

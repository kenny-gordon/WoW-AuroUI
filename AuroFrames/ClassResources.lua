-- AuroFrames' class resources (M5d), AuroUI's own bars on its player frame
-- for Forever's classes:
--   * a strip of flat squares for point resources: combo points (rogues,
--     and druids in cat form) and holy power (paladins). Each square is a
--     status bar spanning one point, so a restricted power value is handed
--     to the bars as it is and still fills the right squares (EverSuit's
--     answer);
--   * a thin mana bar for druids while shapeshifted;
--   * totem timers for shamans: one icon per totem slot with the client's
--     countdown. Right-click destroys the totem through a secure button.
--     Placing totems belongs to AuroBars (M7).
-- The strip and totems sit above the player frame, clear of its top-edge
-- icons; the mana bar lies over the bottom of its power bar. They fade and
-- hide with it.
--
-- Nothing is written to, hooked on or reparented from Blizzard's resource
-- bars. They belong to Blizzard's player frame, which the Cleaner parks with
-- it, and they come back with it (frame type Blizzard or Both).
local _, frames = ...
local engine = AuroEngine
local UnitFrame, Media, Skin = engine.UnitFrame, engine.Media, engine.Skin
local isSecret = engine.IsSecret

local PT = (Enum and Enum.PowerType) or {}
local MANA, ENERGY = PT.Mana or 0, PT.Energy or 3
local COMBO = { power = PT.ComboPoints or 4, token = "COMBO_POINTS", color = { 1, 0.96, 0.41 } }
local HOLY = { power = PT.HolyPower or 9, token = "HOLY_POWER", color = { 0.95, 0.9, 0.6 } }
-- Which point power each class shows; cat: druids only in cat form (energy).
local POINTS = { ROGUE = { COMBO }, DRUID = { COMBO, cat = true }, PALADIN = { HOLY } }
local MAX_POINTS = 10
local SQUARE_GAP = 1
local ROW_GAP = 2
frames.TOTEM_SLOTS = 4
-- Blizzard's shaman order: earth, fire, water, air.
local TOTEM_ORDER = { 2, 1, 3, 4 }
local TOP_ICON_KEYS = { "showCombatIcons", "showRoleIcon", "showStateIcons", "showHappiness" }

local holder              -- the strip and mana bar, built on first use
local totems = {}         -- secure totem buttons, by position
frames.classResources = { totems = totems }
-- FRM-36: the point strip and totem row above or below the player frame.
frames.classResourcePositions = {
    { value = "above", label = "Above the player frame" },
    { value = "below", label = "Below the player frame" },
}

-- The point on the player frame and the one on the resource that meets it,
-- and the sign of the gap between them.
local function side(db)
    if db.classResources.position == "below" then return "TOPLEFT", "BOTTOMLEFT", -1 end
    return "BOTTOMLEFT", "TOPLEFT", 1
end

local function readable(kind, ok, value)
    if ok and not isSecret(value) and type(value) == kind then return value end
end

local function playerClass()
    local _, class = UnitClass("player")
    return class
end

local function inVehicle()
    return readable("boolean", pcall(UnitHasVehicleUI, "player")) == true
end

-- The player's power type, or the last one read while it is restricted.
local lastPowerType
local function powerType()
    local value = readable("number", pcall(UnitPowerType, "player"))
    if value ~= nil then lastPowerType = value end
    return lastPowerType
end

-- The point power the player shows now and its maximum, or nil.
function frames:PointPower()
    local list = POINTS[playerClass()]
    if not list or (list.cat and powerType() ~= ENERGY) then return nil end
    for _, spec in ipairs(list) do
        local max = readable("number", pcall(UnitPowerMax, "player", spec.power))
        if max and max >= 1 and max <= MAX_POINTS then return spec, math.floor(max) end
    end
end

local function color(spec)
    local native = type(PowerBarColor) == "table" and PowerBarColor[spec.token]
    if type(native) == "table" and type(native.r) == "number" then return native.r, native.g, native.b end
    return spec.color[1], spec.color[2], spec.color[3]
end

-- Room above the player frame: close, unless status icons sit on its top
-- edge (they go on the portrait while there is one).
local function topGap(db)
    if UnitFrame:Resolve(db.units.player, db, "showPortrait") then return ROW_GAP end
    for _, key in ipairs(TOP_ICON_KEYS) do
        if UnitFrame:Resolve(db.units.player, db, key) then return 11 end
    end
    return ROW_GAP
end

-- The strip and mana bar ----------------------------------------------------------------------

local EVENTS = { "UPDATE_SHAPESHIFT_FORM", "PLAYER_ENTERING_WORLD", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED",
    "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "PLAYER_TOTEM_UPDATE" }
local UNIT_EVENTS = { "UNIT_POWER_FREQUENT", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
    "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }

local function build(player)
    local frame = CreateFrame("Frame", "AuroFramesClassResources", player)
    engine.Appearance:SetOwner(frame, "AuroFrames")
    frame.squares = {}
    frame.strip = CreateFrame("Frame", nil, frame)
    local mana = Media:CreateStatusBar(frame)
    mana.bg = mana:CreateTexture(nil, "BACKGROUND")
    mana.bg:SetAllPoints(mana)
    -- A hairline between the power bar and the mana over its bottom.
    mana.line = mana:CreateTexture(nil, "OVERLAY")
    mana.line:SetPoint("BOTTOMLEFT", mana, "TOPLEFT")
    mana.line:SetPoint("BOTTOMRIGHT", mana, "TOPRIGHT")
    mana.line:SetColorTexture(0, 0, 0, 1)
    local blue = type(PowerBarColor) == "table" and PowerBarColor.MANA
    local r, g, b = 0, 0.55, 1
    if type(blue) == "table" and type(blue.r) == "number" then r, g, b = blue.r, blue.g, blue.b end
    mana:SetStatusBarColor(r, g, b)
    Media:SetBarBackground(mana.bg, r * 0.15, g * 0.15, b * 0.15, 1)
    frame.mana = mana
    frame:SetScript("OnEvent", function(_, event, ...)
        if event == "PLAYER_TOTEM_UPDATE" then frames:UpdateTotems() else frames:UpdateClassResources() end
        if event == "PLAYER_ENTERING_WORLD" then frames:UpdateTotems() end
    end)
    return frame
end

local function square(i)
    local item = holder.squares[i]
    if item then return item end
    item = CreateFrame("Frame", nil, holder.strip)
    Skin:Flat(item, "surface", "border")
    item.fill = Media:CreateStatusBar(item)
    item.fill:SetMinMaxValues(i - 1, i)
    item.fill.bg = item.fill:CreateTexture(nil, "BACKGROUND")
    item.fill.bg:SetAllPoints(item.fill)
    holder.squares[i] = item
    return item
end

local function listen(on)
    holder:UnregisterAllEvents()
    if not on then return end
    for _, event in ipairs(EVENTS) do pcall(holder.RegisterEvent, holder, event) end
    for _, event in ipairs(UNIT_EVENTS) do pcall(holder.RegisterUnitEvent, holder, event, "player") end
end

-- Fills the strip and mana bar from the player's power; any time, in combat
-- too (they are not secure).
function frames:UpdateClassResources()
    if not holder or not holder.active then return end
    local db, player = self.db, self.created.player
    local cfg = db.classResources
    local vehicle = inVehicle()
    local px = engine.Pixel:Px(1, player)
    local width = player:GetWidth()
    local state = player.auro or {}
    local edge = tonumber(state.edge) or 0
    -- The bars' side of the frame, beside the portrait.
    local left = math.max(0, (tonumber(state.barLeft) or edge) - edge)
    local right = math.max(0, (tonumber(state.barRight) or edge) - edge)
    -- Druid mana while shapeshifted, over the bottom of the power bar (an
    -- overlay, the user's choice), so the frame keeps its shape; the power still
    -- reads from the bar's top part, which fills the same width.
    local mana = holder.mana
    local current = powerType()
    if cfg.druidMana and playerClass() == "DRUID" and not vehicle and current ~= nil and current ~= MANA then
        local bar = player.power and player.power:IsShown() and player.power or player.health
        local height = math.max(3, math.floor((bar:GetHeight() or 10) * 0.4 + 0.5))
        mana:ClearAllPoints()
        mana:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
        mana:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
        mana:SetHeight(height)
        mana.line:SetHeight(px)
        mana:SetFrameLevel(bar:GetFrameLevel() + 2)
        local ok, max = pcall(UnitPowerMax, "player", MANA)
        if ok then pcall(mana.SetMinMaxValues, mana, 0, max) end
        local got, value = pcall(UnitPower, "player", MANA)
        if not (got and pcall(mana.SetValue, mana, value)) then mana:SetValue(0) end
        mana:Show()
    else
        mana:Hide()
    end
    -- The point strip above the bars' side.
    local y = holder.gap
    local spec, max = nil, nil
    if not vehicle then spec, max = self:PointPower() end
    local strip = holder.strip
    if not spec then
        strip:Hide()
        holder.points = nil
        return
    end
    local height = cfg.height
    width = math.max(1, width - left - right)
    strip:ClearAllPoints()
    local point, relPoint, sign = holder.point, holder.relPoint, holder.sign
    strip:SetPoint(point, player, relPoint, left, sign * y)
    strip:SetSize(width, height)
    local each = (width - (max - 1) * SQUARE_GAP) / max
    local r, g, b = color(spec)
    local ok, value = pcall(UnitPower, "player", spec.power)
    for i = 1, math.max(max, #holder.squares) do
        local item = square(i)
        if i <= max then
            item:ClearAllPoints()
            item:SetPoint("TOPLEFT", strip, "TOPLEFT", (i - 1) * (each + SQUARE_GAP), 0)
            item:SetSize(each, height)
            local fill = item.fill
            fill:ClearAllPoints()
            fill:SetPoint("TOPLEFT", item, "TOPLEFT", px, -px)
            fill:SetPoint("BOTTOMRIGHT", item, "BOTTOMRIGHT", -px, px)
            fill:SetStatusBarColor(r, g, b)
            Media:SetBarBackground(fill.bg, r * 0.15, g * 0.15, b * 0.15, 1)
            -- A restricted value goes to the bar as it is; the client fills it.
            if not (ok and pcall(fill.SetValue, fill, value)) then fill:SetValue(0) end
            item:Show()
        else
            item:Hide()
        end
    end
    strip:Show()
    holder.points = { spec = spec, max = max }
end

-- Totems ---------------------------------------------------------------------------------------

local function totemSlot(index)
    local order = type(SHAMAN_TOTEM_PRIORITIES) == "table" and SHAMAN_TOTEM_PRIORITIES or TOTEM_ORDER
    return order[index] or index
end

-- A secure button per slot: right-click destroys the totem. The button is
-- always there while totems are on (secure buttons cannot be shown or hidden
-- in combat); an empty slot hides only its face.
local function totemButton(index, player)
    local button = totems[index]
    if button then return button end
    local slot = totemSlot(index)
    button = CreateFrame("Button", "AuroFramesTotem" .. index, player, "SecureActionButtonTemplate")
    -- Both: Forever's secure action handler ignores mouse-up clicks while
    -- ActionButtonUseKeyDown is on, and acts once on whichever it is set to.
    button:RegisterForClicks("RightButtonUp", "RightButtonDown")
    button:SetAttribute("type2", "destroytotem")
    button:SetAttribute("totem-slot", slot)
    button.slot = slot
    local face = CreateFrame("Frame", nil, button)
    face:SetAllPoints(button)
    engine.Appearance:SetOwner(face, "AuroFrames")
    Skin:Flat(face, "surface", "border")
    face.icon = face:CreateTexture(nil, "ARTWORK")
    local ok, cooldown = pcall(CreateFrame, "Cooldown", nil, face, "CooldownFrameTemplate")
    if not ok or not cooldown then cooldown = CreateFrame("Cooldown", nil, face) end
    cooldown:SetAllPoints(face.icon)
    if cooldown.SetDrawEdge then cooldown:SetDrawEdge(false) end
    -- The client draws the countdown, so a restricted time still shows.
    if cooldown.SetHideCountdownNumbers then cooldown:SetHideCountdownNumbers(false) end
    face.cooldown = cooldown
    face:Hide()
    button.face = face
    button:SetScript("OnEnter", function(self)
        if not self.face:IsShown() then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if pcall(GameTooltip.SetTotem, GameTooltip, self.slot) then GameTooltip:Show() else GameTooltip:Hide() end
    end)
    button:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    totems[index] = button
    return button
end

-- Shows each slot's totem with its countdown; any time, in combat too.
function frames:UpdateTotems()
    for _, button in ipairs(totems) do
        local face = button.face
        local ok, have, _, start, duration, icon = pcall(GetTotemInfo, button.slot)
        -- Restricted "have": the icon decides (an empty slot has none).
        local present = ok and (isSecret(have) or have == true or have == 1)
        if present and not isSecret(have) and not isSecret(icon) and (icon == nil or icon == "") then present = false end
        if present then
            pcall(face.icon.SetTexture, face.icon, icon)
            if not pcall(face.cooldown.SetCooldown, face.cooldown, start, duration) then face.cooldown:Clear() end
            face:Show()
        else
            face.cooldown:Clear()
            face:Hide()
            if GameTooltip:GetOwner() == button then GameTooltip:Hide() end
        end
    end
end

local function placeTotems(player, db, shown)
    local cfg = db.classResources
    local size, gap = cfg.totemSize, holder and holder.gap or topGap(db)
    local point, relPoint, sign = side(db)
    local px = engine.Pixel:Px(1, player)
    for index = 1, frames.TOTEM_SLOTS do
        local button = shown and totemButton(index, player) or totems[index]
        if button then
            if shown then
                button:ClearAllPoints()
                button:SetPoint(point, player, relPoint, (index - 1) * (size + ROW_GAP), sign * gap)
                button:SetSize(size, size)
                local icon = button.face.icon
                icon:ClearAllPoints()
                icon:SetPoint("TOPLEFT", button.face, "TOPLEFT", px, -px)
                icon:SetPoint("BOTTOMRIGHT", button.face, "BOTTOMRIGHT", -px, px)
                local zoom = engine.Appearance:Get("AuroFrames", "iconZoom") / 100
                icon:SetTexCoord(zoom, 1 - zoom, zoom, 1 - zoom)
                button:Show()
            else
                button:Hide()
            end
        end
    end
end

-- Brings the resources in line with db. shown: the module is on. Out of combat.
function frames:ApplyClassResources(db, shown)
    local player = self.created.player
    local cfg = db.classResources
    local own = shown and cfg.enabled and player ~= nil and self:ShowsOwn(db.units.player.display)
    if own and not holder then holder = build(player) end
    if holder then
        holder.active = own and true or false
        holder.point, holder.relPoint, holder.sign = side(db)
        -- Below, nothing sits on the frame's bottom edge: always close.
        holder.gap = holder.sign > 0 and topGap(db) or ROW_GAP
        listen(own)
        holder:SetShown(own and true or false)
    end
    placeTotems(player, db, own and cfg.totems and playerClass() == "SHAMAN")
    if own then
        self:UpdateClassResources()
        self:UpdateTotems()
    end
end
frames.classResources.holder = function() return holder end

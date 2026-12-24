-- Client-drawn auras (D6): Blizzard's AuraContainer finds, sorts, times and
-- colors auras itself, in combat too, when Forever hides aura data from
-- addons. AuroFrames' player buff boxes and the unit frame aura rows
-- (UnitFrameAuras.lua) use it; AuroPlates later.
--
-- Rules learned on Forever:
--   * a client button is painted once, when the client creates it. The
--     client can make it forbidden without IsForbidden saying so, and a later
--     repaint (accents change on group and spec changes) then errors. So
--     nothing here is handed to the Skin, Media or icon-zoom trackers: a new
--     border color, font or zoom reaches buttons created afterwards, and all
--     of them after a reload;
--   * its regions are anchored before they are registered with the button
--     (SetIcon, SetApplicationCount, SetDurationText): registered regions
--     cannot be moved;
--   * text the player can turn off (time, stacks) sits on an addon-owned
--     layer, so turning it off never touches the client's own bindings.
local _, engine = ...
local Auras = {}
engine.Auras = Auras

local SafeString = engine.SafeString

-- Untyped debuffs get a plain red border; weapon enchants purple. Typed
-- debuffs take the client's own dispel colors.
Auras.UNTYPED = { 0.8, 0.15, 0.15, 1 }
Auras.WEAPON = { 0.6, 0.3, 0.9, 1 }

function Auras:ContainersSupported()
    return type(AuraContainerSortMethod) == "table" and type(AuraContainerSortDirection) == "table"
        and type(AnchorUtil) == "table" and type(AnchorUtil.FlowDirection) == "table"
end

function Auras:WeaponsSupported()
    return type(AuraContainerItemEnchantmentSlot) == "table"
end

local warned = {}
local function warn(owner, key, message)
    if warned[owner .. key] then return end
    warned[owner .. key] = true
    engine.Log:Warn(owner, "auras." .. key, message)
end
Auras.Warn = function(_, owner, key, message) warn(owner, key, message) end

local function try(owner, key, message, fn, ...)
    local ok, failure = pcall(fn, ...)
    if not ok then warn(owner, key, message .. ": " .. SafeString(failure, "restricted error")) end
    return ok, failure
end
Auras.Try = function(_, owner, key, message, fn, ...) return try(owner, key, message, fn, ...) end

-- A container for one unit, or nil and the reason when the client refuses.
function Auras:CreateContainer(owner, parent, name)
    local ok, container = pcall(CreateFrame, "AuraContainer", name, parent, "CustomAuraContainerTemplate")
    if ok and container then return container end
    warn(owner, "container", "AuraContainer is unavailable: " .. SafeString(container, "restricted error"))
    return nil
end

-- Clearing leftover icons. On Forever a container can keep an aura that has
-- ended: each time a druid changes form, Leader of the Pack ends and starts
-- again, and the old icon stays beside the new one until a reload. Reading
-- every aura again drops the leftovers. The containers given to KeepFresh do
-- so shortly after your druid changes form, twice because the aura can follow
-- the form a moment later, and for everyone when a fight ends.
local fresh = {}
local SHIFT_DELAYS = { 0.3, 1.5 }

function Auras:KeepFresh(container)
    fresh[#fresh + 1] = container
end

function Auras:Refresh()
    for _, container in ipairs(fresh) do
        try("AuroEngine", "refresh", "leftover aura icons cannot be cleared", function() container:UpdateAllAuras() end)
    end
end

local watcher = CreateFrame("Frame")
Auras.watcher = watcher
watcher:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
watcher:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then return Auras:Refresh() end
    local _, class = UnitClass("player")
    if class ~= "DRUID" then return end
    for _, delay in ipairs(SHIFT_DELAYS) do C_Timer.After(delay, function() Auras:Refresh() end) end
end)

-- The sort choices players get, in the client's terms.
Auras.sorts = {
    { value = "time", label = "Time left" },
    { value = "name", label = "Name" },
    { value = "index", label = "Order applied" },
}

function Auras:SortMethod(choice)
    local method, direction = AuraContainerSortMethod, AuraContainerSortDirection
    if choice == "name" then return method.Name, direction.Normal end
    if choice == "index" then return method.AuraInstanceIDOnly, direction.Normal end
    -- Longest first, as Blizzard's buff frame.
    return method.Expiration, direction.Reverse
end

-- The flow for a box growing left (from its right edge) or right.
function Auras:Flow(container, parent, growth, lineSize)
    local right = growth == "right"
    local anchor = right and "TOPLEFT" or "TOPRIGHT"
    container:ClearAllPoints()
    container:SetPoint(anchor, parent, anchor, 0, 0)
    container:SetFlowLayoutAnchorPoint(anchor)
    container:SetFlowLayoutGrowthDirection(right and AnchorUtil.FlowDirection.Right or AnchorUtil.FlowDirection.Left,
        AnchorUtil.FlowDirection.Down)
    container:SetFlowLayoutMaximumLineSize(lineSize)
end

local function colorMap(untyped)
    if type(CreateColor) ~= "function" then return nil end
    -- Entries must be color objects: the client calls GetRGBA on them.
    return { None = CreateColor(untyped[1], untyped[2], untyped[3], untyped[4] or 1) }
end

-- One-shot text: the number font at size, outlined, not tracked.
local function setFont(owner, text, size)
    local path = engine.Media:GetFont(nil, owner)
    if not pcall(text.SetFont, text, path, size, "OUTLINE") then text:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE") end
end

local function textSizes(size)
    local time = math.max(8, math.min(14, math.floor(size * 0.42)))
    return time, math.max(8, time)
end

-- A frame on one of the client's behaviour templates, or a plain frame.
local function layer(parent)
    local ok, frame = pcall(CreateFrame, "Frame", nil, parent, "DisableUntrustedLayoutScriptsTemplate")
    if not ok or not frame then frame = CreateFrame("Frame", nil, parent) end
    frame:SetAllPoints(parent)
    return frame
end

-- Paints a client-created button once.
-- opts: owner (module name), border (color; nil: the skin border), dispel
-- (debuffs: the border shows the debuff type), cancel (right-click cancels),
-- size, showTime, showStacks (default on), sweep (a timer swipe over the
-- icon, where the client can drive one), tooltip (anchor point), refresh
-- (a one-pixel accent frame the client shows in the aura's refresh window,
-- when recasting keeps the time left; for your own auras).
function Auras:StyleButton(button, opts)
    local owner = opts.owner
    engine.Appearance:SetOwner(button, owner)
    local px = engine.Pixel:Px(1, button)
    local border = opts.border or engine.Skin:GetColors(owner).border
    local edges = {}
    for i = 1, 4 do
        local edge = button:CreateTexture(nil, "BORDER")
        edge:SetColorTexture(border[1], border[2], border[3], border[4] or 1)
        edges[i] = edge
    end
    edges[1]:SetPoint("TOPLEFT"); edges[1]:SetPoint("TOPRIGHT")
    edges[2]:SetPoint("BOTTOMLEFT"); edges[2]:SetPoint("BOTTOMRIGHT")
    edges[3]:SetPoint("TOPLEFT"); edges[3]:SetPoint("BOTTOMLEFT")
    edges[4]:SetPoint("TOPRIGHT"); edges[4]:SetPoint("BOTTOMRIGHT")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", px, -px)
    icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -px, px)
    local zoom = engine.Appearance:Get(owner, "iconZoom") / 100
    icon:SetTexCoord(zoom, 1 - zoom, zoom, 1 - zoom)
    -- The swipe, under the text; only where the client drives it.
    local sweep = false
    if opts.sweep and type(button.SetDurationCooldown) == "function" then
        local made, cooldown = pcall(CreateFrame, "Cooldown", nil, button, "CooldownFrameTemplate")
        if made and cooldown then
            cooldown:SetAllPoints(icon)
            if cooldown.SetDrawEdge then cooldown:SetDrawEdge(false) end
            if cooldown.SetReverse then cooldown:SetReverse(true) end
            if cooldown.SetHideCountdownNumbers then cooldown:SetHideCountdownNumbers(true) end
            cooldown.noCooldownCount = true
            if try(owner, "sweep", "aura timer sweeps are unavailable", button.SetDurationCooldown, button, cooldown) then
                sweep = cooldown
            else
                cooldown:Hide()
            end
        end
    end
    -- The stacks and time sit on their own layers, so the settings hide a
    -- layer and never the client's binding.
    local countLayer, timeLayer = layer(button), layer(button)
    if sweep then
        countLayer:SetFrameLevel(sweep:GetFrameLevel() + 1)
        timeLayer:SetFrameLevel(sweep:GetFrameLevel() + 1)
    end
    local count = countLayer:CreateFontString(nil, "OVERLAY")
    count:SetPoint("TOPRIGHT", button, "TOPRIGHT", -px, -px)
    local time = timeLayer:CreateFontString(nil, "OVERLAY")
    time:SetPoint("BOTTOM", timeLayer, "BOTTOM", 0, px)
    -- The refresh frame: the client shows its edges in the window; the
    -- setting shows or hides the addon-owned layer they sit on.
    local refresh = false
    if opts.refresh and type(button.AddPandemicRegion) == "function" then
        local refreshLayer = layer(button)
        refreshLayer:SetFrameLevel(timeLayer:GetFrameLevel() + 1)
        local accent = engine.Skin:GetColors(owner).accent or { 1, 0.82, 0, 1 }
        local added = true
        for i = 1, 4 do
            local edge = refreshLayer:CreateTexture(nil, "OVERLAY")
            edge:SetColorTexture(accent[1], accent[2], accent[3], 1)
            if i == 1 then edge:SetPoint("TOPLEFT"); edge:SetPoint("TOPRIGHT"); edge:SetHeight(px)
            elseif i == 2 then edge:SetPoint("BOTTOMLEFT"); edge:SetPoint("BOTTOMRIGHT"); edge:SetHeight(px)
            elseif i == 3 then edge:SetPoint("TOPLEFT"); edge:SetPoint("BOTTOMLEFT"); edge:SetWidth(px)
            else edge:SetPoint("TOPRIGHT"); edge:SetPoint("BOTTOMRIGHT"); edge:SetWidth(px) end
            edge:Hide()
            added = added and try(owner, "refresh", "the refresh highlight is unavailable",
                button.AddPandemicRegion, button, edge) and true
        end
        if added then refresh = refreshLayer else refreshLayer:Hide() end
    end
    button.auro = { owner = owner, edges = edges, icon = icon, count = count, time = time, timeLayer = timeLayer,
        countLayer = countLayer, sweep = sweep, refresh = refresh }
    self:SizeButton(button, opts.size, opts.showTime, opts.showStacks)
    if opts.tooltip and button.SetTooltipAnchorPoint then
        try(owner, "tooltip", "aura tooltips cannot be anchored", button.SetTooltipAnchorPoint, button, opts.tooltip)
    end
    if opts.cancel then
        try(owner, "cancel", "right-click cancelling is unavailable", button.SetCancelAuraButtons, button, "RightButtonUp")
    end
    try(owner, "regions", "aura icons cannot be drawn", button.SetIcon, button, icon)
    try(owner, "regions", "aura icons cannot be drawn", button.SetApplicationCount, button, count)
    try(owner, "regions", "aura icons cannot be drawn", button.SetDurationText, button, time)
    if opts.dispel and button.AddDispelTypeTexture and Enum and Enum.CustomAuraButtonDispelTypeTextureStyle then
        local map = colorMap(opts.border or self.UNTYPED)
        for _, edge in ipairs(edges) do
            edge:SetColorTexture(1, 1, 1, 1)
            try(owner, "dispel", "debuff type borders are unavailable", button.AddDispelTypeTexture, button, edge, {
                style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
                showWithoutDispelType = true,
                customDispelColorMap = map,
            })
        end
    end
    return button
end

-- Resizes a styled button (out of combat). A button the client has made
-- forbidden is left alone. showStacks: nil or true shows them.
function Auras:SizeButton(button, size, showTime, showStacks)
    local state = button.auro
    if not state or (button.IsForbidden and button:IsForbidden()) then return false end
    return pcall(function()
        button:SetSize(size, size)
        local px = engine.Pixel:Px(1, button)
        local edges = state.edges
        edges[1]:SetHeight(px); edges[2]:SetHeight(px); edges[3]:SetWidth(px); edges[4]:SetWidth(px)
        local timeSize, countSize = textSizes(size)
        setFont(state.owner, state.time, timeSize)
        setFont(state.owner, state.count, countSize)
        state.timeLayer:SetShown(showTime and true or false)
        state.countLayer:SetShown(showStacks ~= false)
    end)
end

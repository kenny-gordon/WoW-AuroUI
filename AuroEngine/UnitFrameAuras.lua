-- Unit frame auras (M5d), a part of the engine builder (UnitFrame.lua):
--   * aura rows under the frame, below its detail row: buffs, then debuffs,
--     left to right, in as many rows as the counts need (EverSuit's rows);
--   * a debuff type border on the frame (the dispel highlight).
-- Forever hides aura data from addons in combat, so both are client-drawn
-- AuraContainers (Auras.lua). The client finds, filters, sorts and times the
-- auras and colors the borders, and AuroUI only places and paints the
-- buttons, each one once.
--
-- Containers cannot be destroyed and their groups cannot be removed, so each
-- filter set (the counts and "only mine") gets its own container, kept for
-- reuse when the set comes back (EverSuit's signatures).
--
-- There is no hidden-aura list: the client draws the rows and takes no list
-- of names to skip. EverSuit's list only reached its own icons, which Forever
-- never used for frame rows.
local _, engine = ...
local UnitFrame, Auras = engine.UnitFrame, engine.Auras
local isSecret = engine.IsSecret

local GAP = 1
UnitFrame.AURA_GAP = GAP
-- Blizzard's debuff type colors, for the border. Untyped debuffs draw none.
UnitFrame.DISPEL_COLORS = {
    Magic = { 0.2, 0.6, 1 }, Curse = { 0.6, 0, 1 }, Disease = { 0.6, 0.4, 0 }, Poison = { 0, 0.6, 0 },
}
local BORDER = 2

local function option(frame, key) return UnitFrame:Option(frame, key) end

local function dispelSupported()
    return Auras:ContainersSupported() and type(Enum) == "table"
        and type(Enum.CustomAuraButtonDispelTypeTextureStyle) == "table"
end

-- Icon size, columns, rows and height of the aura rows for these options
-- (no rows: height 0). Frames below are moved by this height.
function UnitFrame:AuraGeometry(cfg, shared)
    local width = self:Resolve(cfg, shared, "width")
    local size = math.max(1, math.min(self:Resolve(cfg, shared, "auraSize"), width))
    local count = self:Resolve(cfg, shared, "buffCount") + self:Resolve(cfg, shared, "debuffCount")
    if count <= 0 or not Auras:ContainersSupported() then return size, 0, 0, 0 end
    local columns = math.max(1, math.floor((width + GAP) / (size + GAP)))
    local rows = math.ceil(count / columns)
    return size, columns, rows, rows * (size + GAP)
end

function UnitFrame:AuraRoom(cfg, shared)
    local _, _, _, height = self:AuraGeometry(cfg, shared)
    return height
end

local function geometry(frame)
    return UnitFrame:AuraGeometry(frame.auro.cfg, frame.auro.shared)
end

-- A container follows its unit by itself; it is told when the frame's unit
-- changes (vehicles), which can be in combat.
local function setUnit(container, unit)
    if not container or container.auroUnit == unit then return end
    if pcall(container.SetUnit, container, unit) then container.auroUnit = unit end
end

-- Aura rows ------------------------------------------------------------------------------------

-- Whole counts, so 3 and 3.0 are the same set.
local function count(frame, key) return math.floor(option(frame, key) + 0.5) end

local function signature(frame)
    return table.concat({ string.format("%d", count(frame, "buffCount")), string.format("%d", count(frame, "debuffCount")),
        tostring(option(frame, "onlyMyBuffs")), tostring(option(frame, "onlyMyDebuffs")) }, ":")
end

local function initializer(frame, harmful)
    return function(button)
        local state = frame.auro
        state.auraButtons[#state.auraButtons + 1] = button
        Auras:StyleButton(button, {
            owner = state.owner,
            border = harmful and Auras.UNTYPED or nil,
            dispel = harmful,
            size = geometry(frame),
            showTime = option(frame, "auraTime"),
            showStacks = option(frame, "auraStacks"),
            -- Always made where the client can drive it; the setting shows it.
            sweep = true,
        })
        local sweep = button.auro.sweep
        if sweep then sweep:SetShown(option(frame, "auraSweep") and true or false) end
    end
end

local function build(frame)
    local state = frame.auro
    local container = Auras:CreateContainer(state.owner, frame.auraRow, nil)
    if not container then return false end
    local buffs, debuffs, groups = count(frame, "buffCount"), count(frame, "debuffCount"), {}
    local ok = Auras:Try(state.owner, "rows", "the frame aura rows could not be set up", function()
        if buffs > 0 then
            container:AddAuraGroup("buffs", option(frame, "onlyMyBuffs") and "HELPFUL|PLAYER" or "HELPFUL",
                { maxFrameCount = buffs, initializeFrame = initializer(frame, false) })
            groups[#groups + 1] = "buffs"
        end
        if debuffs > 0 then
            container:AddAuraGroup("debuffs", option(frame, "onlyMyDebuffs") and "HARMFUL|PLAYER" or "HARMFUL",
                { maxFrameCount = debuffs, initializeFrame = initializer(frame, true) })
            groups[#groups + 1] = "debuffs"
        end
    end)
    if not ok then
        container:Hide()
        return false
    end
    container.auroGroups = groups
    return container
end

local function configureRows(frame)
    local state = frame.auro
    local size, columns, rows, height = geometry(frame)
    local current = state.auraContainer
    if rows == 0 then
        if current then current:Hide() end
        state.auraContainer = nil
        if frame.auraRow then frame.auraRow:Hide() end
        return
    end
    local row = frame.auraRow
    if not row then
        row = CreateFrame("Frame", nil, frame)
        frame.auraRow = row
    end
    local line = columns * (size + GAP) - GAP
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -(GAP + UnitFrame:DetailHeight(state.cfg, state.shared)))
    row:SetSize(line, height)
    row:Show()
    local key = signature(frame)
    local container = state.auraContainers[key]
    if container == nil then
        container = build(frame)
        state.auraContainers[key] = container
    end
    if current and current ~= container then current:Hide() end
    state.auraContainer = container or nil
    if container then
        Auras:Try(state.owner, "rowLayout", "the frame aura rows could not be laid out", function()
            Auras:Flow(container, row, "right", line)
            local layout = { elementSpacing = GAP, lineSpacing = GAP, elementWidth = size, elementHeight = size }
            for _, group in ipairs(container.auroGroups) do container:SetAuraGroupLayout(group, layout) end
        end)
        setUnit(container, frame.unit)
        container:Show()
    end
    local showTime, showStacks, showSweep = option(frame, "auraTime"), option(frame, "auraStacks"), option(frame, "auraSweep")
    for _, button in ipairs(state.auraButtons) do
        if Auras:SizeButton(button, size, showTime, showStacks) and button.auro.sweep then
            button.auro.sweep:SetShown(showSweep and true or false)
        end
    end
end

-- The debuff type border ------------------------------------------------------------------

local function dispelColors()
    if type(CreateColor) ~= "function" then return nil end
    -- Color objects: the client calls GetRGBA on them.
    local map = { None = CreateColor(0, 0, 0, 0) }
    for kind, color in pairs(UnitFrame.DISPEL_COLORS) do map[kind] = CreateColor(color[1], color[2], color[3], 1) end
    return map
end

-- The one button: invisible itself, its four edges line the frame. Clicks
-- pass through to the unit button.
local function paintBorder(frame, button)
    local owner = frame.auro.owner
    local px = engine.Pixel:Px(1, frame)
    button:SetSize(px, px)
    if button.SetMouseMotionEnabled then pcall(button.SetMouseMotionEnabled, button, false) end
    if button.SetMouseClickEnabled then pcall(button.SetMouseClickEnabled, button, false) end
    local size, edges = engine.Pixel:Px(BORDER, frame), {}
    for i, points in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = button:CreateTexture(nil, "OVERLAY")
        edge:SetColorTexture(1, 1, 1, 1)
        edge:SetPoint(points[1], frame, points[1])
        edge:SetPoint(points[2], frame, points[2])
        if i <= 2 then edge:SetHeight(size) else edge:SetWidth(size) end
        Auras:Try(owner, "border", "debuff type borders are unavailable", button.AddDispelTypeTexture, button, edge, {
            style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
            showWithoutDispelType = false,
            customDispelColorMap = dispelColors(),
        })
        edges[i] = edge
    end
    button.auro = { edges = edges }
end

local function buildBorder(frame, filter)
    local layer = frame.dispelBorder
    local container = Auras:CreateContainer(frame.auro.owner, layer, nil)
    if not container then return false end
    container:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    local options = { maxFrameCount = 1, initializeFrame = function(button) paintBorder(frame, button) end }
    -- A client that refuses the "you can dispel" filter gets every debuff.
    local ok = pcall(container.AddAuraGroup, container, "dispel", filter, options)
    if not ok and filter ~= "HARMFUL" then ok = pcall(container.AddAuraGroup, container, "dispel", "HARMFUL", options) end
    if not ok then
        Auras:Warn(frame.auro.owner, "border", "debuff type borders are unavailable.")
        container:Hide()
        return false
    end
    return container
end

-- Friends only: an enemy's debuffs are yours. Unknown (restricted) shows.
function UnitFrame:UpdateDispelBorder(frame)
    local container = frame.auro.dispelContainer
    if not container then return end
    local ok, friendly = pcall(UnitCanAssist, "player", frame.unit)
    if ok and not isSecret(friendly) and not friendly then
        container:Hide()
        return
    end
    setUnit(container, frame.unit)
    container:Show()
end

local function configureBorder(frame)
    local state = frame.auro
    local wanted
    if option(frame, "dispelHighlight") and dispelSupported() then
        local layer = frame.dispelBorder
        if not layer then
            layer = CreateFrame("Frame", nil, frame)
            layer:SetAllPoints(frame)
            layer:SetFrameLevel(frame.overlay:GetFrameLevel() + 1)
            layer.containers = {}
            frame.dispelBorder = layer
        end
        local filter = option(frame, "dispelOnlyMine") and "HARMFUL|RAID" or "HARMFUL"
        if layer.containers[filter] == nil then layer.containers[filter] = buildBorder(frame, filter) end
        wanted = layer.containers[filter] or nil
    end
    if frame.dispelBorder then
        for _, container in pairs(frame.dispelBorder.containers) do
            if container and container ~= wanted then container:Hide() end
        end
    end
    state.dispelContainer = wanted
    UnitFrame:UpdateDispelBorder(frame)
end

-- The part ------------------------------------------------------------------------------------------

local function configure(frame)
    local state = frame.auro
    state.auraButtons = state.auraButtons or {}
    state.auraContainers = state.auraContainers or {}
    configureRows(frame)
    configureBorder(frame)
end

local function update(frame)
    setUnit(frame.auro.auraContainer, frame.unit)
    UnitFrame:UpdateDispelBorder(frame)
end

UnitFrame:AddPart({
    defaults = {
        buffCount = 0, debuffCount = 0, auraSize = 18, onlyMyBuffs = false, onlyMyDebuffs = false,
        auraTime = false, auraStacks = true, auraSweep = true, dispelHighlight = false, dispelOnlyMine = false,
    },
    configure = configure,
    update = update,
    unitEvents = {
        UNIT_FACTION = function(frame) UnitFrame:UpdateDispelBorder(frame) end,
    },
})

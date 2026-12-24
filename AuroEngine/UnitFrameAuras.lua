-- Unit frame auras (M5d), a part of the engine builder (UnitFrame.lua):
--   * aura rows under the frame, below its detail row: buffs, then debuffs,
--     left to right, in as many rows as the counts need;
--     or, in a compact group cell, one line inside the health bar: debuffs
--     from the left and buffs from the right (Blizzard's raid frames);
--   * a debuff type border on the frame (the dispel highlight), and the
--     debuff type badge: a square in the type's color, outlined in black,
--     at the health bar's top right (Grid2's and Cell's indicator).
-- Forever hides aura data from addons in combat, so both are client-drawn
-- AuraContainers (Auras.lua). The client finds, filters, sorts and times the
-- auras and colors the borders, and AuroUI only places and paints the
-- buttons, each one once.
--
-- Containers cannot be destroyed and their groups cannot be removed, so each
-- filter set (the counts and "only mine") gets its own container, kept for
-- reuse when the set comes back.
--
-- There is no hidden-aura list: the client draws the rows and takes no list
-- of names to skip.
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
-- (no rows: height 0). Frames below are moved by this height. Auras inside
-- a compact cell take no room below it.
function UnitFrame:AuraGeometry(cfg, shared)
    local width = self:Resolve(cfg, shared, "width")
    local size = math.max(1, math.min(self:Resolve(cfg, shared, "auraSize"), width))
    local count = self:Resolve(cfg, shared, "buffCount") + self:Resolve(cfg, shared, "debuffCount")
    if count <= 0 or not Auras:ContainersSupported() or self:Resolve(cfg, shared, "auraPlacement") == "inside" then
        return size, 0, 0, 0
    end
    local columns = math.max(1, math.floor((width + GAP) / (size + GAP)))
    local rows = math.ceil(count / columns)
    return size, columns, rows, rows * (size + GAP)
end

function UnitFrame:AuraRoom(cfg, shared)
    local _, _, _, height = self:AuraGeometry(cfg, shared)
    return height
end

local function inside(frame) return option(frame, "auraPlacement") == "inside" end

-- Inside a compact cell: one line along the bottom of the health bar,
-- debuffs from the left and buffs from the right, each in half the width,
-- as Blizzard's raid frames. Icon size and icons a side.
local function insideGeometry(frame)
    local state = frame.auro
    local width = state.healthWidth or option(frame, "width")
    local height = state.healthHeight or option(frame, "height")
    local size = math.max(1, math.min(option(frame, "auraSize"), height - 2))
    local half = math.max(1, math.floor(((width - 2) / 2 + GAP) / (size + GAP)))
    return size, half
end

-- The height an inside aura line takes from the health bar (0: none), for
-- the builder's fitted text.
-- Places the row below the frame and its detail row; a plain frame, so this
-- also runs in combat.
function UnitFrame:PlaceAuraRow(frame)
    local row, state = frame.auraRow, frame.auro
    if not row or inside(frame) or not state.cfg then return end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -(GAP + UnitFrame:DetailRoom(frame) + engine.Theme:EdgeRoom(frame)))
end

-- The detail row's room under this frame now: none while it is empty.
function UnitFrame:DetailRoom(frame)
    local state = frame.auro
    if state.detailEmpty then return 0 end
    return self:DetailHeight(state.cfg, state.shared)
end

function UnitFrame:InsideAuraHeight(frame)
    if not inside(frame) or not Auras:ContainersSupported() then return 0 end
    if math.floor(option(frame, "buffCount") + 0.5) + math.floor(option(frame, "debuffCount") + 0.5) <= 0 then
        return 0
    end
    return (insideGeometry(frame))
end

local function iconSize(frame)
    if inside(frame) then return (insideGeometry(frame)) end
    return (UnitFrame:AuraGeometry(frame.auro.cfg, frame.auro.shared))
end

-- A container follows its unit by itself; it is told when the frame's unit
-- changes (vehicles, a header reassigning it), which can be in combat.
local function setUnit(container, unit)
    if not container or container.auroUnit == unit then return end
    if pcall(container.SetUnit, container, unit) then container.auroUnit = unit end
end

-- Aura rows ------------------------------------------------------------------------------------

-- Whole counts, so 3 and 3.0 are the same set.
local function count(frame, key) return math.floor(option(frame, key) + 0.5) end

-- Buffs that last longer than this (Fortitude, Mark of the Wild) are left
-- out by "Only short buffs", so heals over time and shields keep their place.
UnitFrame.SHORT_BUFF = 60

-- The containers a frame needs: { side, groups = { { key, filter, count,
-- harmful, mine, short } } }. mine: only your own, so the refresh highlight
-- means something; short: the client leaves out long buffs.
local function layoutOf(frame)
    local buffs, debuffs = count(frame, "buffCount"), count(frame, "debuffCount")
    local myBuffs, myDebuffs = option(frame, "onlyMyBuffs") and true or false, option(frame, "onlyMyDebuffs") and true or false
    local buffFilter = myBuffs and "HELPFUL|PLAYER" or "HELPFUL"
    local debuffFilter = myDebuffs and "HARMFUL|PLAYER" or "HARMFUL"
    local short = option(frame, "shortBuffs") and true or false
    if inside(frame) then
        local _, half = insideGeometry(frame)
        return {
            { side = "LEFT", groups = { { "debuffs", debuffFilter, math.min(debuffs, half), true, myDebuffs, false } } },
            { side = "RIGHT", groups = { { "buffs", buffFilter, math.min(buffs, half), false, myBuffs, short } } },
        }
    end
    return { { side = "BELOW", groups = { { "buffs", buffFilter, buffs, false, myBuffs, short },
        { "debuffs", debuffFilter, debuffs, true, myDebuffs, false } } } }
end

local function signature(layout)
    local parts = {}
    for _, spec in ipairs(layout) do
        for _, group in ipairs(spec.groups) do
            parts[#parts + 1] = spec.side .. group[1] .. group[2] .. string.format("%d", group[3])
                .. (group[6] and "short" or "")
        end
    end
    return table.concat(parts, ":")
end

local function total(layout)
    local sum = 0
    for _, spec in ipairs(layout) do
        for _, group in ipairs(spec.groups) do sum = sum + group[3] end
    end
    return sum
end

local function initializer(frame, harmful, mine)
    return function(button)
        local state = frame.auro
        state.auraButtons[#state.auraButtons + 1] = button
        Auras:StyleButton(button, {
            owner = state.owner,
            border = harmful and Auras.UNTYPED or nil,
            dispel = harmful,
            size = iconSize(frame),
            showTime = option(frame, "auraTime"),
            showStacks = option(frame, "auraStacks"),
            -- Always made where the client can drive it; the setting shows it.
            sweep = true,
            refresh = mine,
        })
        local sweep = button.auro.sweep
        if sweep then sweep:SetShown(option(frame, "auraSweep") and true or false) end
        if button.auro.refresh then button.auro.refresh:SetShown(option(frame, "auraRefresh") and true or false) end
    end
end

-- One container with spec's groups (those with icons), or false.
local function build(frame, spec)
    local state = frame.auro
    local container = Auras:CreateContainer(state.owner, frame.auraRow, nil)
    if not container then return false end
    local groups = {}
    local ok = Auras:Try(state.owner, "rows", "the frame aura rows could not be set up", function()
        for _, group in ipairs(spec.groups) do
            if group[3] > 0 then
                local options = { maxFrameCount = group[3], initializeFrame = initializer(frame, group[4], group[5]) }
                -- A client without candidate filters gets every buff.
                if group[6] then
                    options.candidateFilters = { maxDuration = UnitFrame.SHORT_BUFF }
                    if not pcall(container.AddAuraGroup, container, group[1], group[2], options) then
                        options.candidateFilters = nil
                        container:AddAuraGroup(group[1], group[2], options)
                    end
                else
                    container:AddAuraGroup(group[1], group[2], options)
                end
                groups[#groups + 1] = group[1]
            end
        end
    end)
    if not ok then
        container:Hide()
        return false
    end
    container.auroGroups, container.auroSide = groups, spec.side
    Auras:KeepFresh(container)
    return container
end

-- The containers for a layout, built once; false when the client refused one.
local function buildSet(frame, layout)
    local set = {}
    for _, spec in ipairs(layout) do
        if total({ spec }) > 0 then
            local container = build(frame, spec)
            if not container then return false end
            set[#set + 1] = container
        end
    end
    return set
end

local function hideSet(set)
    for _, container in ipairs(set or {}) do container:Hide() end
end

local function configureRows(frame)
    local state = frame.auro
    local layout = layoutOf(frame)
    local current = state.auraSet
    if total(layout) == 0 or not Auras:ContainersSupported() then
        hideSet(current)
        state.auraSet, state.auraContainer = nil, nil
        if frame.auraRow then frame.auraRow:Hide() end
        return
    end
    local row = frame.auraRow
    if not row then
        row = CreateFrame("Frame", nil, frame)
        frame.auraRow = row
    end
    local size, line, height
    row:ClearAllPoints()
    if inside(frame) then
        local half
        size, half = insideGeometry(frame)
        line, height = half * (size + GAP) - GAP, size
        local px = engine.Pixel:Px(1, frame)
        -- Over the health bar, above its text.
        row:SetPoint("BOTTOMLEFT", frame.health, "BOTTOMLEFT", px, px)
        row:SetPoint("BOTTOMRIGHT", frame.health, "BOTTOMRIGHT", -px, px)
        row:SetHeight(height)
        row:SetFrameLevel(frame.overlay:GetFrameLevel() + 1)
    else
        local columns, rows
        size, columns, rows, height = UnitFrame:AuraGeometry(state.cfg, state.shared)
        line = columns * (size + GAP) - GAP
        row:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -(GAP + UnitFrame:DetailRoom(frame) + engine.Theme:EdgeRoom(frame)))
        row:SetSize(line, height)
    end
    row:Show()
    local key = signature(layout)
    local set = state.auraContainers[key]
    if set == nil then
        set = buildSet(frame, layout)
        state.auraContainers[key] = set
    end
    if current and current ~= set then hideSet(current) end
    state.auraSet = set or nil
    -- The single container below the frame (tests and callers read it).
    state.auraContainer = set and set[1] or nil
    for _, container in ipairs(set or {}) do
        Auras:Try(state.owner, "rowLayout", "the frame aura rows could not be laid out", function()
            -- Buffs inside a cell grow from the right edge; everything else from the left.
            Auras:Flow(container, row, container.auroSide == "RIGHT" and "left" or "right", line)
            local layout = { elementSpacing = GAP, lineSpacing = GAP, elementWidth = size, elementHeight = size }
            for _, group in ipairs(container.auroGroups) do container:SetAuraGroupLayout(group, layout) end
        end)
        setUnit(container, frame.unit)
        container:Show()
    end
    local showTime, showStacks, showSweep = option(frame, "auraTime"), option(frame, "auraStacks"), option(frame, "auraSweep")
    for _, button in ipairs(state.auraButtons) do
        if Auras:SizeButton(button, size, showTime, showStacks) then
            if button.auro.sweep then button.auro.sweep:SetShown(showSweep and true or false) end
            if button.auro.refresh then button.auro.refresh:SetShown(option(frame, "auraRefresh") and true or false) end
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

-- The badge's outline: black for every type, nothing without one.
local function outlineColors()
    if type(CreateColor) ~= "function" then return nil end
    local map = { None = CreateColor(0, 0, 0, 0) }
    for kind in pairs(UnitFrame.DISPEL_COLORS) do map[kind] = CreateColor(0, 0, 0, 1) end
    return map
end

-- The badge: line-sized, a quarter of the frame's height (6 to 10).
local BADGE_INSET = 2
function UnitFrame:BadgeSize(height)
    return math.max(6, math.min(10, math.floor(height * 0.25 + 0.5)))
end

local function badgeShown(frame)
    return option(frame, "dispelBadge") == true and dispelSupported()
end

-- The room the badge takes from the right end of the text line.
function UnitFrame:BadgeInset(frame)
    if not badgeShown(frame) then return 0 end
    return BADGE_INSET + self:BadgeSize(option(frame, "height")) + 2
end

local function placeBadge(frame, outline, badge)
    local px = engine.Pixel:Px(1, frame)
    local size = engine.Pixel:Px(UnitFrame:BadgeSize(option(frame, "height")), frame)
    outline:ClearAllPoints()
    outline:SetSize(size + 2 * px, size + 2 * px)
    outline:SetPoint("TOPRIGHT", frame.health, "TOPRIGHT", -engine.Pixel:Px(BADGE_INSET, frame), -px)
    badge:SetSize(size, size)
    badge:SetPoint("CENTER", outline, "CENTER", 0, 0)
end

-- The one button: invisible itself; its four edges line the frame, and the
-- badge sits on the health bar. The client paints both from the same aura.
-- Clicks pass through to the unit button.
local function paintBorder(frame, button, border, badge)
    local owner = frame.auro.owner
    local px = engine.Pixel:Px(1, frame)
    button:SetSize(px, px)
    if button.SetMouseMotionEnabled then pcall(button.SetMouseMotionEnabled, button, false) end
    if button.SetMouseClickEnabled then pcall(button.SetMouseClickEnabled, button, false) end
    local function paint(texture, colors)
        Auras:Try(owner, "border", "debuff type borders are unavailable", button.AddDispelTypeTexture, button, texture, {
            style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
            showWithoutDispelType = false,
            customDispelColorMap = colors,
        })
    end
    local size, edges = engine.Pixel:Px(BORDER, frame), {}
    if border then
        for i, points in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
            { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local edge = button:CreateTexture(nil, "OVERLAY")
            edge:SetColorTexture(1, 1, 1, 1)
            edge:SetPoint(points[1], frame, points[1])
            edge:SetPoint(points[2], frame, points[2])
            if i <= 2 then edge:SetHeight(size) else edge:SetWidth(size) end
            paint(edge, dispelColors())
            edges[i] = edge
        end
    end
    button.auro = { edges = edges }
    if badge then
        local outline = button:CreateTexture(nil, "OVERLAY", nil, 6)
        outline:SetColorTexture(1, 1, 1, 1)
        local square = button:CreateTexture(nil, "OVERLAY", nil, 7)
        square:SetColorTexture(1, 1, 1, 1)
        placeBadge(frame, outline, square)
        paint(outline, outlineColors())
        paint(square, dispelColors())
        button.auro.badge, button.auro.badgeOutline = square, outline
        local badges = frame.dispelBorder.badges
        badges[#badges + 1] = { outline, square }
    end
end

local function buildBorder(frame, filter, border, badge)
    local layer = frame.dispelBorder
    local container = Auras:CreateContainer(frame.auro.owner, layer, nil)
    if not container then return false end
    container:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    local options = { maxFrameCount = 1,
        initializeFrame = function(button) paintBorder(frame, button, border, badge) end }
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
    local border, badge = option(frame, "dispelHighlight") == true, option(frame, "dispelBadge") == true
    if (border or badge) and dispelSupported() then
        local layer = frame.dispelBorder
        if not layer then
            layer = CreateFrame("Frame", nil, frame)
            layer:SetAllPoints(frame)
            -- Above the aggro and target border: a debuff's type comes first.
            layer:SetFrameLevel(frame.overlay:GetFrameLevel() + 2)
            layer.containers, layer.badges = {}, {}
            frame.dispelBorder = layer
        end
        -- A container per filter and parts, built once (the border alone
        -- keeps the filter as its key).
        local filter = option(frame, "dispelOnlyMine") and "HARMFUL|RAID" or "HARMFUL"
        local key = filter .. (border and "" or "-border") .. (badge and "+badge" or "")
        if layer.containers[key] == nil then layer.containers[key] = buildBorder(frame, filter, border, badge) end
        wanted = layer.containers[key] or nil
        -- The frame's size may have changed since the badges were made.
        for _, pair in ipairs(layer.badges) do placeBadge(frame, pair[1], pair[2]) end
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
    for _, container in ipairs(frame.auro.auraSet or {}) do setUnit(container, frame.unit) end
    UnitFrame:UpdateDispelBorder(frame)
end

UnitFrame:AddPart({
    defaults = {
        -- auraPlacement: "below" the frame, or "inside" a compact cell.
        buffCount = 0, debuffCount = 0, auraSize = 18, auraPlacement = "below", onlyMyBuffs = false, onlyMyDebuffs = false,
        -- shortBuffs: leave out buffs over a minute; auraRefresh: your own
        -- icons light up when recasting keeps the time left (the client's
        -- refresh window).
        shortBuffs = false, auraRefresh = true,
        auraTime = false, auraStacks = true, auraSweep = true, dispelHighlight = false, dispelOnlyMine = false,
        dispelBadge = false,
    },
    configure = configure,
    update = update,
    unitEvents = {
        UNIT_FACTION = function(frame) UnitFrame:UpdateDispelBorder(frame) end,
    },
})

-- Private auras ----------------------------------------------------------------------------------
-- Auras the client keeps from addons entirely (boss mechanics). Addons only
-- give the client a spot (C_UnitAuras.AddPrivateAuraAnchor) and it draws the
-- icon there itself. A few slots sit centred on the health bar, above its
-- text, on group cells (off on the solo frames). An anchor
-- names a unit, so it is made again when the frame's unit changes, and
-- removed while the frame is hidden.

local MAX_PRIVATE = 4

local function privateSupported()
    return type(C_UnitAuras) == "table" and type(C_UnitAuras.AddPrivateAuraAnchor) == "function"
        and type(C_UnitAuras.RemovePrivateAuraAnchor) == "function"
end

local function clearPrivate(frame)
    local holder = frame.privateAuras
    if not holder then return end
    for _, slot in ipairs(holder.slots) do
        if slot.anchorID then
            pcall(C_UnitAuras.RemovePrivateAuraAnchor, slot.anchorID)
            slot.anchorID = nil
        end
    end
    holder.unit = nil
end

local function anchorPrivate(frame)
    local holder = frame.privateAuras
    if not holder or holder.count == 0 or not frame:IsShown() or holder.unit == frame.unit then return end
    clearPrivate(frame)
    if frame.unit == "none" then return end
    for i = 1, holder.count do
        local slot = holder.slots[i]
        local ok, id = pcall(C_UnitAuras.AddPrivateAuraAnchor, {
            -- isContainer is a required field of the client's argument struct.
            unitToken = frame.unit, auraIndex = i, parent = slot, isContainer = false,
            showCountdownFrame = true, showCountdownNumbers = false,
            iconInfo = {
                iconWidth = holder.size, iconHeight = holder.size,
                iconAnchor = { point = "CENTER", relativeTo = slot, relativePoint = "CENTER", offsetX = 0, offsetY = 0 },
            },
        })
        if ok and not isSecret(id) and type(id) == "number" then
            slot.anchorID = id
        else
            Auras:Warn(frame.auro.owner, "private", "private aura anchors are unavailable.")
        end
    end
    holder.unit = frame.unit
end

local function configurePrivate(frame)
    local wanted = math.max(0, math.min(MAX_PRIVATE, math.floor(option(frame, "privateAuras") + 0.5)))
    if not privateSupported() then wanted = 0 end
    local holder = frame.privateAuras
    if wanted == 0 and not holder then return end
    if not holder then
        holder = CreateFrame("Frame", nil, frame)
        holder.slots = {}
        frame.privateAuras = holder
        frame:HookScript("OnShow", anchorPrivate)
        frame:HookScript("OnHide", clearPrivate)
    end
    clearPrivate(frame)
    local state = frame.auro
    local size = math.max(8, math.min(option(frame, "privateAuraSize"), (state.healthHeight or 20) - 2))
    local fit = math.max(1, math.floor(((state.healthWidth or option(frame, "width")) + GAP) / (size + GAP)))
    local count = math.min(wanted, fit)
    holder.count, holder.size = count, size
    holder:ClearAllPoints()
    holder:SetPoint("CENTER", frame.health, "CENTER", 0, 0)
    holder:SetSize(math.max(1, count * (size + GAP) - GAP), size)
    holder:SetFrameLevel(frame.overlay:GetFrameLevel() + 3)
    for i = 1, math.max(count, #holder.slots) do
        local slot = holder.slots[i]
        if not slot then
            slot = CreateFrame("Frame", nil, holder)
            holder.slots[i] = slot
        end
        slot:ClearAllPoints()
        slot:SetSize(size, size)
        slot:SetPoint("TOPLEFT", holder, "TOPLEFT", (i - 1) * (size + GAP), 0)
        slot:SetShown(i <= count)
    end
    holder:SetShown(count > 0)
    anchorPrivate(frame)
end

UnitFrame:AddPart({
    defaults = { privateAuras = 0, privateAuraSize = 18 },
    configure = configurePrivate,
    update = anchorPrivate,
})

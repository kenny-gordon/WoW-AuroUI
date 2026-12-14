-- AuroFrames' player buff and debuff boxes, in place of Blizzard's BuffFrame
-- and DebuffFrame (EverSuit's Player auras). Each box is an AuraContainer
-- (AuroEngine.Auras): the client finds, sorts and times the auras, draws
-- their tooltips and cancels a buff on right-click, in combat too. AuroUI
-- only places the box and paints each button once.
--
-- Like the cast bar they have a frame type (AuroUI, Blizzard, both, hidden),
-- so Blizzard's buff frame is always one choice away. Blizzard's frame stays
-- when the client cannot build a container. Its events are silenced while
-- hidden (the Cleaner's buffs group), the fix for EverSuit 0.4.0's "secret
-- number" error.
local _, frames = ...
local engine = AuroEngine
local Auras = engine.Auras

-- EverSuit's spot: two boxes left of the minimap, buffs above debuffs.
frames.auraPositions = {
    buffs = { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -214, y = -4 },
    debuffs = { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -214, y = -103 },
}
-- Blizzard Classic and Modern: Blizzard's buff and debuff frames' top right corners.
for _, name in ipairs({ "classic", "modern" }) do
    frames.layouts[name].buffs = { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -255, y = -10 }
    frames.layouts[name].debuffs = { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -270, y = -155 }
end
frames.AURA_GAP = 2
frames.auraGrowths = { { value = "left", label = "Left" }, { value = "right", label = "Right" } }
local MAX_AURAS = 40

local BOXES = {
    { key = "buffs", filter = "HELPFUL", name = "AuroFramesBuffs" },
    { key = "debuffs", filter = "HARMFUL", name = "AuroFramesDebuffs" },
}
local holders = {}         -- key -> holder, built on first use
local failed = false       -- the client refused a container: Blizzard's frame stays
local buttons = {}         -- every client button painted, for resizing
frames.auraHolders = holders

function frames:PlayerAurasSupported()
    return not failed and Auras:ContainersSupported()
end

function frames:PlayerAurasShown(db)
    return self:ShowsOwn(db.playerAuras.display) and self:PlayerAurasSupported()
end

-- Icons fill the box width: perRow icons and the gaps between them.
function frames:AuraIconSize(cfg)
    return math.max(8, math.floor((cfg.width - (cfg.perRow - 1) * self.AURA_GAP) / cfg.perRow))
end

local function initializer(box, weapon)
    return function(button)
        local cfg = frames.db.playerAuras
        buttons[#buttons + 1] = button
        Auras:StyleButton(button, {
            owner = "AuroFrames",
            border = weapon and Auras.WEAPON or (box.key == "debuffs" and Auras.UNTYPED or nil),
            dispel = box.key == "debuffs",
            cancel = box.key == "buffs",
            size = frames:AuraIconSize(cfg),
            showTime = cfg.showTime,
            tooltip = "ANCHOR_BOTTOMLEFT",
        })
    end
end

local function build(box)
    local holder = CreateFrame("Frame", box.name, UIParent)
    holder:SetClampedToScreen(true)
    local container = Auras:CreateContainer("AuroFrames", holder, box.name .. "Container")
    if not container then return nil end
    holder.container, holder.box = container, box
    local ok = Auras:Try("AuroFrames", "groups", "the aura box could not be set up", function()
        container:SetUnit("player")
        container:AddAuraGroup(box.key, box.filter, { maxFrameCount = MAX_AURAS, initializeFrame = initializer(box) })
        -- Temporary weapon enchants (poisons, oils, shaman weapons) join the buffs.
        if box.key == "buffs" and Auras:WeaponsSupported() then
            for _, slot in ipairs({ AuraContainerItemEnchantmentSlot.MainHand, AuraContainerItemEnchantmentSlot.OffHand }) do
                container:AddItemEnchantment(slot, { initializeFrame = initializer(box, true) })
            end
            holder.weapons = true
        end
    end)
    if not ok then
        container:Hide()
        holder:Hide()
        return nil
    end
    holders[box.key] = holder
    return holder
end

local function configure(holder, cfg)
    local container, key = holder.container, holder.box.key
    local size, gap = frames:AuraIconSize(cfg), frames.AURA_GAP
    holder:SetSize(cfg.width, cfg.height)
    return Auras:Try("AuroFrames", "layout", "the aura box could not be laid out", function()
        Auras:Flow(container, holder, cfg.growth, cfg.width)
        local layout = { elementSpacing = gap, lineSpacing = gap, elementWidth = size, elementHeight = size }
        container:SetAuraGroupLayout(key, layout)
        container:SetAuraGroupSortMethod(key, Auras:SortMethod(cfg.sort))
        if holder.weapons then container:SetItemEnchantmentLayout(layout) end
        container:Show()
    end)
end

-- Brings the boxes in line with db. shown: the module is on. Out of combat.
function frames:ApplyPlayerAuras(db, shown)
    local cfg = db.playerAuras
    local own = shown and self:PlayerAurasShown(db)
    if own then
        for _, box in ipairs(BOXES) do
            local holder = holders[box.key] or build(box)
            if not holder or not configure(holder, cfg) then
                failed = true
                own = false
                break
            end
            self:Position(holder, db.positions[box.key])
            holder:Show()
        end
        if own then
            local size = self:AuraIconSize(cfg)
            for _, button in ipairs(buttons) do Auras:SizeButton(button, size, cfg.showTime) end
        end
    end
    if not own then
        for _, holder in pairs(holders) do
            holder.container:Hide()
            holder:Hide()
        end
    end
    local handle = self.handle
    if handle then
        local display = cfg.display
        if shown and (display == "hidden" or (display == "ever" and own)) then
            handle:HideBlizzard("buffs")
        else
            handle:RestoreBlizzard("buffs")
        end
    end
end

-- The boxes at their default spot follow AuroMaps' map: their right edge
-- keeps a gap from the map's left edge (minimapLeft). The saved x is kept in
-- step, so the layout editor shows where they are. Moving a box sideways
-- stops following; resetting it starts again. Blizzard's Classic and Modern
-- layouts keep their boxes at Blizzard's spot, so only Aurochs follows.
frames.AURA_MAP_GAP = 12
local followed = {} -- key -> the x the boxes were last given

local function following()
    return engine.Layout:GetActiveLayout() == "aurochs"
end

-- After the layout editor saved a box: a sideways move stops following.
function frames:AuraBoxMoved(db, key)
    if not following() then return end
    local position, default = db.positions[key], frames.auraPositions[key]
    if position.point == default.point and position.relPoint == default.relPoint and position.x == default.x then
        db.playerAuras.followMinimap = true
    elseif position.x ~= (followed[key] or default.x) then
        db.playerAuras.followMinimap = false
    end
end

function frames:FollowMinimap(db)
    if not db.playerAuras.followMinimap or not following() then return end
    local left = engine.Layout:GetShared("minimapLeft")
    local width = engine.SafeNumber(UIParent:GetWidth())
    for key, default in pairs(frames.auraPositions) do
        local position = db.positions[key]
        if position.point == default.point and position.relPoint == default.relPoint then
            local x = default.x
            if type(left) == "number" and width then
                x = math.floor((left - width - frames.AURA_MAP_GAP) * 10 + 0.5) / 10
            end
            position.x, followed[key] = x, x
        end
    end
end

function frames:PlacePlayerAuras(db)
    self:FollowMinimap(db)
    for key, holder in pairs(holders) do self:Position(holder, db.positions[key]) end
end

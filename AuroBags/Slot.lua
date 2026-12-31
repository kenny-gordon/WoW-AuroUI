-- One flat bag slot (BAG-01, BAG-05) on Blizzard's
-- ContainerFrameItemButtonTemplate, as Bagnon and Baganator do, so every
-- native interaction works: use in combat, links, dress-up, splitting,
-- selling, depositing into Blizzard's bank, the tooltip and comparison.
--
-- The template finds its bag through its parent's ID (GetBagID) and its slot
-- through its own ID; AuroBags gives it nothing else. No field is written on
-- the button: AuroBags' regions and state live in the `parts` weak table.
-- The template's own art is faded to alpha 0, its handlers left intact.
local addonName, bags = ...
local engine = AuroEngine
local Skin, Media, Pixel = engine.Skin, engine.Media, engine.Pixel
local SafeNumber = engine.SafeNumber

local TEMPLATE = "ContainerFrameItemButtonTemplate"
local TINT_ALPHA = 0.4
local BAG_ART_ALPHA = 0.4
local QUEST_BORDER = { 1, 0.82, 0 }
local SET_COLOR = { 0.2, 0.75, 1 }
local DEFAULT_QUALITY = {
    [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 }, [6] = { 0.9, 0.8, 0.5 }, [7] = { 0, 0.8, 1 },
}

local parts = setmetatable({}, { __mode = "k" })
bags.parts = parts

function bags.QualityColor(quality)
    local colors = rawget(_G, "ITEM_QUALITY_COLORS")
    local c = type(colors) == "table" and colors[quality]
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    c = DEFAULT_QUALITY[quality] or DEFAULT_QUALITY[0]
    return c[1], c[2], c[3]
end

local function formatCount(n)
    if n >= 1e6 then return string.format("%.1fm", n / 1e6) end
    if n >= 1e4 then return string.format("%.0fk", n / 1e3) end
    return tostring(n)
end

-- Bag frames --------------------------------------------------------------------------------------
-- One frame per bag carries the bag ID the template reads.

local bagFrames = setmetatable({}, { __mode = "k" })
function bags.BagFrame(grid, bag)
    bagFrames[grid] = bagFrames[grid] or {}
    local frame = bagFrames[grid][bag]
    if not frame then
        frame = CreateFrame("Frame", nil, grid)
        frame:SetID(bag)
        frame:SetAllPoints(grid)
        bagFrames[grid][bag] = frame
    end
    return frame
end

-- Creating ----------------------------------------------------------------------------------------

local function fadeTemplate(button)
    for _, region in ipairs({ button:GetRegions() }) do
        if region.SetAlpha then region:SetAlpha(0) end
    end
    for _, child in ipairs({ button:GetChildren() }) do
        if child.SetAlpha then child:SetAlpha(0) end
    end
end

-- Special bag space has no item tooltip of its own: say what it takes.
local function emptyTooltip(button)
    local part = parts[button]
    if not part or part.info or not part.kind then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(part.kind.label .. " space", 1, 1, 1)
    GameTooltip:AddLine("Only items this bag accepts go here.", 0.8, 0.8, 0.8, true)
    if part.collapsed then
        GameTooltip:AddLine(string.format("%d empty slots of this kind", part.collapsed), 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
end

function bags:StyleSlot(button)
    local part, db = parts[button], self.db
    local size = Pixel:Px(db.slotSize)
    button:SetSize(size, size)
    Media:SetNumberFont(part.count, db.fontSize, "OUTLINE")
    Media:SetNumberFont(part.level, math.max(6, db.fontSize - 1), "OUTLINE")
    Media:SetFont(part.mark, db.fontSize, "OUTLINE")
end

-- Out of combat only: the window builds its buttons before combat or after.
function bags:CreateSlot(grid, bag, slot)
    local button = CreateFrame("ItemButton", nil, bags.BagFrame(grid, bag), TEMPLATE)
    button:SetID(slot)
    button:ClearAllPoints()
    fadeTemplate(button)
    engine.Appearance:SetOwner(button, addonName)
    Skin:Flat(button, "surface", "border")
    local part = { bag = bag, slot = slot }
    parts[button] = part

    part.tint = button:CreateTexture(nil, "BACKGROUND", nil, -7)
    part.tint:SetAllPoints(button)
    part.tint:Hide()
    part.icon = button:CreateTexture(nil, "ARTWORK", nil, 1)
    local inset = Pixel:Px(1, button)
    part.slotArt = button:CreateTexture(nil, "BACKGROUND", nil, 7)
    part.slotArt:SetPoint("TOPLEFT", inset, -inset)
    part.slotArt:SetPoint("BOTTOMRIGHT", -inset, inset)
    part.slotArt:Hide()
    part.icon:SetPoint("TOPLEFT", inset, -inset)
    part.icon:SetPoint("BOTTOMRIGHT", -inset, inset)
    Media:CropIcon(part.icon)

    part.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    part.cooldown:SetAllPoints(part.icon)
    if part.cooldown.SetDrawEdge then part.cooldown:SetDrawEdge(false) end
    Media:StyleCooldown(part.cooldown)

    -- Text and marks above the cooldown swirl.
    local top = CreateFrame("Frame", nil, button)
    top:SetAllPoints(button)
    top:SetFrameLevel(part.cooldown:GetFrameLevel() + 1)
    part.top = top
    part.count = top:CreateFontString(nil, "OVERLAY")
    part.count:SetPoint("BOTTOMRIGHT", -Pixel:Px(3), Pixel:Px(2))
    part.count:SetJustifyH("RIGHT")
    part.level = top:CreateFontString(nil, "OVERLAY")
    part.level:SetPoint("BOTTOMLEFT", Pixel:Px(3), Pixel:Px(2))
    part.level:SetJustifyH("LEFT")
    part.mark = top:CreateFontString(nil, "OVERLAY")
    part.mark:SetPoint("TOPLEFT", Pixel:Px(4), -Pixel:Px(3))
    part.new = top:CreateTexture(nil, "OVERLAY")
    part.new:SetTexture("Interface\\Buttons\\UI-NewItemGlow")
    part.new:SetPoint("TOPLEFT", -Pixel:Px(2), Pixel:Px(2))
    part.new:SetPoint("BOTTOMRIGHT", Pixel:Px(2), -Pixel:Px(2))
    part.new:SetBlendMode("ADD")
    part.new:Hide()
    part.quest = top:CreateTexture(nil, "OVERLAY")
    part.quest:SetSize(Pixel:Px(14), Pixel:Px(14))
    part.quest:SetPoint("TOPRIGHT", Pixel:Px(2), Pixel:Px(2))
    part.quest:Hide()
    part.junk = top:CreateTexture(nil, "OVERLAY")
    part.junk:SetTexture("Interface\\Buttons\\UI-GroupLoot-Coin-Up")
    part.junk:SetSize(Pixel:Px(12), Pixel:Px(12))
    part.junk:SetPoint("TOPLEFT", Pixel:Px(2), -Pixel:Px(2))
    part.junk:Hide()
    -- Equipment set items: an accent bar along the slot's top edge (BAG-13).
    part.set = top:CreateTexture(nil, "OVERLAY")
    part.set:SetPoint("TOPLEFT", inset, -inset)
    part.set:SetPoint("TOPRIGHT", -inset, -inset)
    part.set:SetHeight(Pixel:Px(2))
    part.set:SetColorTexture(SET_COLOR[1], SET_COLOR[2], SET_COLOR[3], 1)
    part.set:Hide()
    -- Items in a special bag (BAG-19): a bar in the bag's color along the bottom.
    part.bagMark = top:CreateTexture(nil, "ARTWORK")
    part.bagMark:SetPoint("BOTTOMLEFT", inset, inset)
    part.bagMark:SetPoint("BOTTOMRIGHT", -inset, inset)
    part.bagMark:SetHeight(Pixel:Px(3))
    part.bagMark:Hide()
    -- Upgrades (BAG-15): a green arrow in the top-right corner.
    part.upgrade = top:CreateTexture(nil, "OVERLAY")
    if not (part.upgrade.SetAtlas and pcall(part.upgrade.SetAtlas, part.upgrade, "bags-greenarrow")) then
        part.upgrade:SetTexture("Interface\\Buttons\\UI-MicroStream-Green")
        part.upgrade:SetTexCoord(0, 1, 1, 0)
    end
    part.upgrade:SetSize(Pixel:Px(12), Pixel:Px(12))
    part.upgrade:SetPoint("TOPRIGHT", -Pixel:Px(1), -Pixel:Px(1))
    part.upgrade:Hide()
    part.dim = top:CreateTexture(nil, "OVERLAY", nil, 7)
    part.dim:SetAllPoints(button)
    part.dim:SetColorTexture(0, 0, 0, 0.75)
    part.dim:Hide()
    part.highlight = button:CreateTexture(nil, "HIGHLIGHT")
    part.highlight:SetAllPoints(part.icon)
    part.highlight:SetColorTexture(1, 1, 1, 0.15)

    button:HookScript("OnEnter", emptyTooltip)
    self:StyleSlot(button)
    return button
end

-- Drawing -----------------------------------------------------------------------------------------

function bags:SetSlotKind(button, kind)
    local part = parts[button]
    part.kind = kind
    if kind then
        part.tint:SetColorTexture(kind.color[1], kind.color[2], kind.color[3], TINT_ALPHA)
        part.tint:Show()
    else
        part.tint:Hide()
    end
end

function bags:SetCollapsed(button, count)
    parts[button].collapsed = count
end

-- Dimmed when the search leaves it out, or another bag is highlighted.
function bags:UpdateDim(button)
    local part = parts[button]
    local dim = self.focusBag ~= nil and part.bag ~= self.focusBag
    if not dim then
        if part.info then
            dim = not self:MatchesSearch(part.info, part.bag, part.slot)
        else
            dim = self:Searching()
        end
    end
    part.dim:SetShown(dim)
end

function bags:UpdateCooldown(button)
    local part = parts[button]
    local get = C_Container and C_Container.GetContainerItemCooldown
    local ok, start, duration = false, nil, nil
    if part.info and type(get) == "function" then ok, start, duration = pcall(get, part.bag, part.slot) end
    start, duration = ok and SafeNumber(start) or nil, ok and SafeNumber(duration) or nil
    if start and duration and start > 0 and duration > 0 then
        part.cooldown:SetCooldown(start, duration)
    else
        part.cooldown:Clear()
    end
end

-- Returns whether it is a quest item, and whether its quests are finished.
local function updateQuest(part)
    local quest = bags.QuestInfo(part.bag, part.slot)
    local finished = bags.db.questDoneMarks and bags.QuestLeftover(part.info, part.bag, part.slot) ~= nil
    if quest or finished then
        part.quest:SetTexture(finished and "Interface\\RaidFrame\\ReadyCheck-Ready"
            or quest.questID and not quest.isActive and "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew"
            or "Interface\\DialogFrame\\UI-Dialog-Icon-Alert")
    end
    part.quest:SetShown(quest ~= nil or finished)
    return quest ~= nil, finished
end

local function isNew(part, info)
    local newItems = rawget(_G, "C_NewItems")
    if type(newItems) == "table" and type(newItems.IsNewItem) == "function" then
        local ok, value = pcall(newItems.IsNewItem, part.bag, part.slot)
        if ok then return value == true end
    end
    return info.isNewItem == true
end

-- Behind an empty slot: the picture of the special bag it is in (bagTypeArt),
-- else the theme's faint bull, as on empty action buttons.
local function drawSlotArt(part, empty)
    local picture = empty and part.kind and bags.db.bagTypeArt and bags.BagIcon(part.bag) or nil
    local art = picture or (empty and engine.Theme and engine.Theme:SlotArt()) or nil
    if art then
        part.slotArt:SetTexture(art)
        part.slotArt:SetDesaturated(picture ~= nil)
        part.slotArt:SetAlpha(picture and BAG_ART_ALPHA or engine.Theme.SLOT_ALPHA)
        if picture then
            Media:CropIcon(part.slotArt)
        else
            part.slotArt:SetTexCoord(0, 1, 0, 1)
        end
    end
    part.slotArt:SetShown(art ~= nil)
end

local function drawMark(part, kind)
    part.mark:SetText(kind and kind.mark or "")
    if kind then part.mark:SetTextColor(kind.color[1], kind.color[2], kind.color[3]) end
end

-- Redraws one slot. known: info comes from a fresh scan (nil is empty).
function bags:UpdateSlot(button, info, known)
    local part, db = parts[button], self.db
    if not known then info = bags.ItemInfo(part.bag, part.slot) end
    part.info = info
    drawSlotArt(part, not info)
    if not info then
        part.icon:SetTexture(nil)
        part.icon:SetDesaturated(false)
        part.count:SetText(part.collapsed and tostring(part.collapsed) or "")
        part.level:SetText("")
        part.new:Hide()
        part.quest:Hide()
        part.junk:Hide()
        part.set:Hide()
        part.upgrade:Hide()
        part.bagMark:Hide()
        part.cooldown:Clear()
        local kind = part.kind
        if kind then
            Skin:SetBorderColor(button, kind.color[1], kind.color[2], kind.color[3], 1)
            drawMark(part, kind)
        else
            Skin:SetBorderColor(button, nil)
            part.mark:SetText("")
        end
        self:UpdateDim(button)
        return
    end
    part.icon:SetTexture(info.iconFileID)
    part.icon:SetDesaturated(info.isLocked == true)
    local stack = SafeNumber(info.stackCount, 1)
    part.count:SetText(stack > 1 and formatCount(stack) or "")
    local quality = SafeNumber(info.quality, 1)
    local level = db.itemLevel and quality > 0 and bags.ItemLevel(info) or nil
    part.level:SetText(level and tostring(level) or "")
    if level then part.level:SetTextColor(bags.QualityColor(quality)) end
    part.new:SetShown(isNew(part, info))
    local coin = self:IsJunk(info) and not info.hasNoValue
    part.junk:SetShown(coin)
    -- The bag's letter shares its corner with the junk coin; the bar stays.
    local kind = db.bagMarks and part.kind or nil
    if kind then part.bagMark:SetColorTexture(kind.color[1], kind.color[2], kind.color[3], 1) end
    part.bagMark:SetShown(kind ~= nil)
    drawMark(part, not coin and kind or nil)
    part.set:SetShown(db.setMarkers and bags.EquipmentSets(part.bag, part.slot) ~= nil)
    local quest, finished = updateQuest(part)
    part.upgrade:SetShown(db.upgradeMarks and not quest and bags.UpgradeOver(info) ~= nil)
    if quest and not finished then
        Skin:SetBorderColor(button, QUEST_BORDER[1], QUEST_BORDER[2], QUEST_BORDER[3], 1)
    elseif db.qualityBorders and quality ~= 1 then
        local r, g, b = bags.QualityColor(quality)
        Skin:SetBorderColor(button, r, g, b, 1)
    else
        Skin:SetBorderColor(button, nil)
    end
    self:UpdateDim(button)
    self:UpdateCooldown(button)
end

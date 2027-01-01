-- The bag window (BAG-01, BAG-04, BAG-06, BAG-07, BAG-12): every bag in one
-- flat grid under a header (title, search, junk, sort, close) and the tab
-- bar, over a footer (bag bar, free space, item count, money).
--
-- Slots are pooled per (bag, slot): each keeps its bag frame and ID, and only
-- its place changes. Buttons are made and placed out of combat; in combat
-- the grid is frozen and redrawn in place, and the rebuild waits.
--
-- Open state (review fix 1): AuroBags never opens or closes Blizzard's bags.
-- The window follows them (parked by the Cleaner, they still open and close)
-- and shows the opposite only after its own close or toggle; Blizzard's
-- explicit open-all and close-all, and the merchant, bank, mail, trade and
-- auction house, realign it.
local addonName, bags = ...
local engine = AuroEngine
local UI, Skin, Media, Pixel = engine.UI, engine.Skin, engine.Media, engine.Pixel
local SafeNumber = engine.SafeNumber
local parts = bags.parts

local HEADER, FOOTER, PAD, GAP = 28, 22, 6, 4
local MIN_WIDTH, BAG_BUTTON = 220, 16
local BACKPACK_ICON = "Interface\\Buttons\\Button-Backpack-Up"
local EMPTY_BAG_ICON = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"

local function Px(n) return Pixel:Px(n) end
-- Measurements, 0 when the client has none yet.
local function measure(value) return SafeNumber(value, 0) end

function bags.FormatMoney(copper)
    copper = math.floor(math.abs(SafeNumber(copper, 0)))
    local get = rawget(_G, "GetMoneyString")
    if type(get) == "function" then
        local ok, text = pcall(get, copper, true)
        if ok and type(text) == "string" and not engine.IsSecret(text) then return text end
    end
    return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

-- Makes a header button wide enough for its text, whatever the font.
function bags.FitButton(button, least)
    local label = button.label
    local width = label.GetUnboundedStringWidth and label:GetUnboundedStringWidth() or label:GetStringWidth()
    button:SetWidth(math.max(Px(least), math.ceil(measure(width)) + 14))
end

local function money()
    local get = rawget(_G, "GetMoney")
    local ok, copper = false, 0
    if type(get) == "function" then ok, copper = pcall(get) end
    return bags.FormatMoney(ok and SafeNumber(copper, 0) or 0)
end

local function inCombat()
    local check = rawget(_G, "InCombatLockdown")
    return type(check) == "function" and check() and true or false
end
bags.InCombat = inCombat

-- Order ------------------------------------------------------------------------------------------

-- "By type": weapons, armor, consumables, trade goods and so on, then
-- subclass and slot, best quality first, then name; junk last.
-- Items the client cannot classify yet sit with the miscellaneous.
local CLASS_RANK = { [2] = 1, [4] = 2, [0] = 3, [7] = 4, [5] = 5, [9] = 6, [6] = 7, [1] = 8, [11] = 9,
    [12] = 10, [13] = 11, [15] = 12 }
local OTHER_RANK, JUNK_RANK = 13, 99

local function sortKey(record, index)
    local info, class = record.info, bags.ItemClass(record.info)
    return {
        rank = bags:IsJunk(info) and JUNK_RANK or (class and CLASS_RANK[class.class]) or OTHER_RANK,
        subclass = class and class.subclass or 0, equipLoc = class and class.equipLoc or "",
        quality = SafeNumber(info.quality, 1), name = bags.ItemName(info), itemID = SafeNumber(info.itemID, 0),
        index = index, record = record,
    }
end

local function byType(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.subclass ~= b.subclass then return a.subclass < b.subclass end
    if a.equipLoc ~= b.equipLoc then return a.equipLoc < b.equipLoc end
    if a.quality ~= b.quality then return a.quality > b.quality end
    if a.name ~= b.name then return a.name < b.name end
    if a.itemID ~= b.itemID then return a.itemID < b.itemID end
    return a.index < b.index
end

function bags.SortByType(records)
    local keys = {}
    for i, record in ipairs(records) do keys[i] = sortKey(record, i) end
    table.sort(keys, byType)
    for i, key in ipairs(keys) do records[i] = key.record end
    return records
end

-- "By quality", "By item level" and "By name": best, highest or first in the
-- alphabet first, then as in "By type".
local COMPARE = {
    quality = function(a, b) return a.quality > b.quality, a.quality ~= b.quality end,
    level = function(a, b) return a.level > b.level, a.level ~= b.level end,
    name = function(a, b) return a.name < b.name, a.name ~= b.name end,
}

-- Sorts item records in place; "bag" keeps them in bag order.
function bags.SortRecords(records, order)
    if order == "type" then return bags.SortByType(records) end
    local compare = COMPARE[order]
    if not compare then return records end
    local keys = {}
    for i, record in ipairs(records) do
        keys[i] = sortKey(record, i)
        keys[i].level = order == "level" and bags.ItemLevel(record.info) or 0
    end
    table.sort(keys, function(a, b)
        local before, differ = compare(a, b)
        if differ then return before end
        return byType(a, b)
    end)
    for i, key in ipairs(keys) do records[i] = key.record end
    return records
end

-- Adds the empty slots to a display list, folded to one per kind with
-- collapseEmpty.
local function addEmpties(visual, empties, collapse)
    local first = {}
    for _, record in ipairs(empties) do
        local key = record.kind or false
        local lead = collapse and first[key]
        if lead then
            lead.collapsed = lead.collapsed + 1
        else
            if collapse then
                record.collapsed = 1
                first[key] = record
            end
            visual[#visual + 1] = record
        end
    end
end

local function sorted(records, db)
    local items, empties = {}, {}
    for _, record in ipairs(records) do
        if record.info then items[#items + 1] = record else empties[#empties + 1] = record end
    end
    return bags.SortRecords(items, db.order), empties
end

-- Display order: bag order, or (compact) items first in the chosen order,
-- then the empty slots. Grouped by kind (Groups.lua), each group follows the
-- order inside; grouped by bag, each bag keeps its own items and empties.
-- Only the display changes; nothing moves in the bags.
function bags:VisualOrder(records)
    local db = self.db
    if not db.compact then return records end
    local visual = {}
    if db.group == "bag" then
        local list, byBag = {}, {}
        for _, record in ipairs(records) do
            local own = byBag[record.bag]
            if not own then
                own = {}
                byBag[record.bag], list[#list + 1] = own, own
            end
            record.group = "bag:" .. record.bag
            own[#own + 1] = record
        end
        for _, own in ipairs(list) do
            local items, empties = sorted(own, db)
            for _, record in ipairs(items) do visual[#visual + 1] = record end
            addEmpties(visual, empties, db.collapseEmpty)
        end
        return visual
    end
    local items, empties = sorted(records, db)
    if db.group == "kind" then
        self:GroupByKind(items)
        for _, record in ipairs(empties) do record.group = "empty" end
    end
    for _, record in ipairs(items) do visual[#visual + 1] = record end
    addEmpties(visual, empties, db.collapseEmpty)
    return visual
end

-- Footer -----------------------------------------------------------------------------------------

local function bagTotals(bag)
    local items, stacks = 0, 0
    for _, button in ipairs(bags.window and bags.window.slots or {}) do
        local part = parts[button]
        if part.info and (bag == nil or part.bag == bag) then
            items, stacks = items + SafeNumber(part.info.stackCount, 1), stacks + 1
        end
    end
    return items, stacks
end
bags.BagTotals = bagTotals

local function freeTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText("Bag space", 1, 1, 1)
    local free, total = bags.FreeSlots()
    GameTooltip:AddDoubleLine("General-purpose", string.format("%d/%d free", free, total), 1, 1, 1, 1, 1, 1)
    local special = false
    for _, bag in ipairs(bags.Containers(bags.db.showKeyring)) do
        local n = bags.SlotCount(bag)
        if n > 0 then
            local open, kind = bags.FreeIn(bag), bags.BagKind(bag)
            special = special or kind ~= nil
            GameTooltip:AddDoubleLine(bags.BagName(bag) .. (kind and (" (" .. kind.label .. ")") or ""),
                string.format("%d/%d free", open, n), 0.8, 0.8, 0.8, 1, 1, 1)
        end
    end
    if special then
        GameTooltip:AddLine("The footer counts general-purpose space; special bags take only their own kind.",
            0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

local function minWidth(window)
    local header = measure(window.title:GetStringWidth()) + Px(90) + measure(window.sort:GetWidth())
        + measure(window.view:GetWidth()) + measure(window.others:GetWidth()) + measure(window.close:GetWidth())
        + Px(PAD * 2 + GAP * 5)
    if window.junk:IsShown() then header = header + measure(window.junk:GetWidth()) + Px(GAP) end
    local footer = measure(window.free:GetStringWidth()) + measure(window.items:GetStringWidth())
        + measure(window.money:GetStringWidth())
        + Px(PAD * 2 + 24)
    if window.bagBar:IsShown() then footer = footer + measure(window.bagBar:GetWidth()) + Px(GAP * 2) end
    return math.max(Px(MIN_WIDTH), header, footer)
end

function bags:UpdateFooter()
    local window = self.window
    if not window then return end
    local free, total, special = bags.FreeSlots()
    local text = string.format("%d/%d free", free, total)
    if special > 0 then text = text .. string.format(" +%d special", special) end
    window.free:SetText(text)
    local items, stacks = bagTotals(nil)
    window.items:SetText(string.format("%d %s", items, items == 1 and "item" or "items"))
    window.itemsDetail = string.format("%d %s in %d %s.", items, items == 1 and "item" or "items", stacks,
        stacks == 1 and "slot" or "slots")
    window.money:SetText(money())
    self:Widen()
end

-- Grows the window when the footer text outgrows it; in combat the slots
-- hold still and the rebuild after combat does it.
function bags:Widen()
    local window = self.window
    if measure(window:GetWidth()) >= minWidth(window) then return end
    if inCombat() then
        self.rebuildPending = true
    else
        self:Layout()
    end
end

function bags:UpdateMoney()
    local window = self.window
    if not window then return end
    window.money:SetText(money())
    self:Widen()
end

-- The bag bar ------------------------------------------------------------------------------------
-- Hover a bag to light its slots; click or drag to pick it up or put the
-- bag on the cursor in its place, out of combat. Right-click for its role.

local bagButtons = setmetatable({}, { __mode = "k" })

function bags:FocusBag(bag)
    self.focusBag = bag
    for _, button in ipairs(self.window and self.window.slots or {}) do self:UpdateDim(button) end
end

local function bagClick(button, mouse)
    local bag = bagButtons[button]
    if mouse == "RightButton" then
        GameTooltip:Hide()
        return bags:OpenBagMenu(button, bag)
    end
    if inCombat() then return bags.Say("bags can be swapped after combat.") end
    local inventory = bags.InventorySlot(bag)
    if not inventory then return end
    local cursorHas, put, pick = rawget(_G, "CursorHasItem"), rawget(_G, "PutItemInBag"),
        rawget(_G, "PickupBagFromSlot")
    if type(cursorHas) == "function" and cursorHas() then
        if type(put) == "function" then pcall(put, inventory) end
    elseif type(pick) == "function" then
        pcall(pick, inventory)
    end
end

local function bagEnter(button)
    local bag = bagButtons[button]
    bags:FocusBag(bag)
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    local n = bags.SlotCount(bag)
    if n == 0 and bag ~= 0 then
        GameTooltip:SetText(rawget(_G, "EQUIP_CONTAINER") or "Empty bag slot", 1, 1, 1)
        GameTooltip:AddLine("Drop a bag here to equip it.", 0.8, 0.8, 0.8, true)
    else
        local kind = bags.BagKind(bag)
        GameTooltip:SetText(bags.BagName(bag), 1, 1, 1)
        GameTooltip:AddLine(string.format("%d/%d free%s", bags.FreeIn(bag), n, kind and (", " .. kind.label) or ""),
            0.8, 0.8, 0.8)
        if kind and (kind.kind == "ammo" or kind.kind == "soul") then
            GameTooltip:AddLine(string.format("%s: %d", kind.kind == "soul" and "Soul shards" or "Ammo",
                (bagTotals(bag))), 0.8, 0.8, 0.8)
        end
        local role = bags.RoleText(bag)
        if role then GameTooltip:AddLine("Used for: " .. role, 1, 0.82, 0, true) end
        if bags.HasBagMenu(bag) then
            GameTooltip:AddLine(bags.CanHaveRole(bag) and "Right-click to choose what goes in it."
                or "Right-click for sorting and junk options.", 0.6, 0.6, 0.6, true)
        end
        if bag ~= 0 then GameTooltip:AddLine("Drag to swap bags out of combat.", 0.6, 0.6, 0.6, true) end
    end
    GameTooltip:Show()
end

local function bagLeave()
    bags:FocusBag(nil)
    GameTooltip:Hide()
end

local function createBagBar(window)
    local bar = CreateFrame("Frame", nil, window)
    bar.buttons = {}
    local size, gap = Px(BAG_BUTTON), Px(2)
    for i, bag in ipairs(bags.BAGS) do
        local button = CreateFrame("Button", nil, bar)
        bagButtons[button] = bag
        button:SetSize(size, size)
        button:SetPoint("LEFT", bar, "LEFT", (i - 1) * (size + gap), 0)
        Skin:Flat(button, "surface", "border")
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", Px(1), -Px(1))
        icon:SetPoint("BOTTOMRIGHT", -Px(1), Px(1))
        Media:CropIcon(icon)
        bar.buttons[i] = { button = button, icon = icon, bag = bag }
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:RegisterForDrag("LeftButton")
        button:SetScript("OnClick", bagClick)
        button:SetScript("OnDragStart", function(self) bagClick(self) end)
        button:SetScript("OnReceiveDrag", function(self) bagClick(self) end)
        button:SetScript("OnEnter", bagEnter)
        button:SetScript("OnLeave", bagLeave)
    end
    bar:SetSize(#bags.BAGS * size + math.max(#bags.BAGS - 1, 0) * gap, size)
    return bar
end

function bags:UpdateBagBar()
    local window = self.window
    if not window then return end
    window.bagBar:SetShown(self.db.bagBar)
    for _, entry in ipairs(window.bagBar.buttons) do
        local icon
        if entry.bag == 0 then
            icon = BACKPACK_ICON
        else
            icon = bags.BagIcon(entry.bag)
        end
        entry.icon:SetTexture(icon or EMPTY_BAG_ICON)
        entry.icon:SetDesaturated(icon == nil)
        local kind = bags.BagKind(entry.bag)
        if kind then
            Skin:SetBorderColor(entry.button, kind.color[1], kind.color[2], kind.color[3], 1)
        else
            Skin:SetBorderColor(entry.button, nil)
        end
    end
end

-- Header -----------------------------------------------------------------------------------------

-- The junk button shows at a merchant while there is junk to sell, and
-- whenever an item is on the cursor, as the place to drop it.
function bags:UpdateHeader()
    local window = self.window
    if not window then return end
    local junk = self:CursorHasItem()
    if not junk and self.atMerchant then
        local count, unknown = self:CountJunk()
        junk = count > 0 or unknown
    end
    window.junk:SetShown(junk and true or false)
    window.junk:SetText(self:CursorHasItem() and "Junk" or "Sell")
    window.view:SetText(self:CursorHasItem() and "Group" or "View")
    window.sort:SetEnabled(self:CanSort())
    for _, button in ipairs({ window.junk, window.view, window.sort, window.others }) do bags.FitButton(button, 40) end
    local anchor = junk and window.junk or window.others
    window.search:ClearAllPoints()
    window.search:SetPoint("LEFT", window.title, "RIGHT", Px(8), 0)
    window.search:SetPoint("RIGHT", anchor, "LEFT", -Px(GAP + 2), 0)
end

-- Position ---------------------------------------------------------------------------------------

bags.DEFAULT_POSITION = { point = "BOTTOMRIGHT", relPoint = "BOTTOMRIGHT", x = -32, y = 40 }

function bags:PlaceWindow()
    local window = self.window
    if not window or inCombat() then return end
    engine.Layout:Place(window, self.db.position)
end

-- Holds the window by its top edge, where it stands, so a new height moves
-- the bottom edge. The defaults stand on their bottom edge, clear of the unit
-- frames whatever the bags' size; this takes over before the open window is
-- first resized. Too low for its height, the client keeps it on the screen
-- (SetClampedToScreen) and the saved spot stays.
local TOP_POINT = { BOTTOMLEFT = "TOPLEFT", BOTTOM = "TOP", BOTTOMRIGHT = "TOPRIGHT",
    LEFT = "TOPLEFT", CENTER = "TOP", RIGHT = "TOPRIGHT" }
function bags:HoldTop()
    local window, position = self.window, self.db.position
    if not window:IsShown() or self.dragging or inCombat() then return end
    local point = TOP_POINT[position.point or "CENTER"]
    if not point then return end
    local width, height = measure(window:GetWidth()), measure(window:GetHeight())
    local x, y = engine.Layout:CentreOf(position, width, height)
    position.relPoint = position.relPoint or position.point or "CENTER"
    position.point = point
    position.x, position.y = engine.Layout:OffsetsFor(position, x, y, width, height)
    self:PlaceWindow()
end

-- Keeps the dragged window's spot in its own anchor.
function bags:SavePosition()
    local window = self.window
    local x, y = window:GetCenter()
    local px, py = UIParent:GetCenter()
    if not (x and y and px and py) then return end
    local scale = (window:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local position = self.db.position
    position.x, position.y = engine.Layout:OffsetsFor(position, x * scale - px, y * scale - py,
        measure(window:GetWidth()) * scale, measure(window:GetHeight()) * scale)
    self:PlaceWindow()
    engine:Fire("LayoutChanged", addonName, "window")
end

-- The window -------------------------------------------------------------------------------------

local function onDragStart(window)
    if inCombat() then return bags.Say("the bags can be moved after combat.") end
    window:StartMoving()
    bags.dragging = true
end

local function onDragStop(window)
    if not bags.dragging then return end
    bags.dragging = nil
    window:StopMovingOrSizing()
    bags:SavePosition()
end

function bags:CreateWindow()
    if self.window then return self.window end
    local window = CreateFrame("Frame", "AuroBagsFrame", UIParent)
    self.window = window
    engine.Appearance:SetOwner(window, addonName)
    window:SetFrameStrata("MEDIUM")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetSize(Px(MIN_WIDTH), Px(HEADER + FOOTER))
    window:Hide()
    Skin:Flat(window, "window", "border")
    Skin:Shadow(window)
    window:SetScript("OnDragStart", onDragStart)
    window:SetScript("OnDragStop", onDragStop)
    window:SetScript("OnShow", function() bags:OnWindowShown() end)
    window:SetScript("OnHide", function(frame)
        onDragStop(frame)
        bags:OnWindowHidden()
    end)
    -- Escape closes it like any panel.
    local special = rawget(_G, "UISpecialFrames")
    if type(special) == "table" then special[#special + 1] = "AuroBagsFrame" end

    window.title, window.close = UI.TitleBar(window, "Bags",
        { left = Px(PAD + 2), top = Px(6), onClose = function() bags:Close() end })

    window.sort = UI.Button(window, "Sort", 40, 20, function() bags:Sort() end)
    window.sort:SetPoint("RIGHT", window.close, "LEFT", -Px(GAP), 0)
    UI.Tooltip(window.sort, "Sort bags", function()
        if not bags:CanSort() then return "This client has no bag sorting." end
        return "Blizzard's bag cleanup. Not in combat."
    end)

    -- How the grid is grouped and sorted (Menu.lua); with an item on the
    -- cursor, the place to put it in a group.
    window.view = UI.Button(window, "View", 40, 20, function(button) bags:OpenViewMenu(button) end)
    window.view:SetPoint("RIGHT", window.sort, "LEFT", -Px(GAP), 0)
    window.view:SetScript("OnReceiveDrag", function(button) bags:OpenViewMenu(button) end)
    UI.Tooltip(window.view, function()
        return bags:CursorHasItem() and "Put in a group" or "View"
    end, function()
        if bags:CursorHasItem() then return "Drop the item here to choose the group it shows in." end
        return "Group the grid by kind of item or by bag, sort it, arrange the groups and make your own. "
            .. "Nothing moves in your bags."
    end)

    -- Other characters' bags and bank (Others.lua), from AuroAlts' records.
    window.others = UI.Button(window, "Alts", 40, 20, function() bags:ToggleOthers() end)
    window.others:SetPoint("RIGHT", window.view, "LEFT", -Px(GAP), 0)
    UI.Tooltip(window.others, "Other characters", function()
        if not bags.OtherCharacters() then return "Turn on AuroAlts to see your other characters' things." end
        return "What your other characters hold in bags, bank and mail or wear, with one search over all of them. "
            .. "Also /auro bags alts."
    end)

    -- Sells junk at a merchant; with an item on the cursor it is a drop
    -- target that marks the item as junk, or unmarks it.
    window.junk = UI.Button(window, "Sell", 40, 20, function()
        if not bags:DropJunk() then bags:SellJunk() end
    end)
    window.junk:SetPoint("RIGHT", window.others, "LEFT", -Px(GAP), 0)
    window.junk:SetScript("OnReceiveDrag", function() bags:DropJunk() end)
    window.junk:Hide()
    UI.Tooltip(window.junk, function()
        return bags:CursorHasItem() and "Mark as junk" or "Sell junk"
    end, function()
        if bags:CursorHasItem() then
            return "Drop the item here to mark it as junk, or to stop treating it as junk. It goes back to its slot."
        end
        local count, unknown = bags:CountJunk()
        local text = string.format("Sells %d junk %s to this merchant, one at a time.", count,
            count == 1 and "item" or "items")
        if unknown then text = text .. " Items whose quest state is unknown are kept." end
        return text .. " Drag an item here to mark or unmark it as junk."
    end)

    window.search = UI.SearchBox(window, 100, 20, "Search")
    window.search:HookScript("OnTextChanged", function(box) bags:SetSearch(box:GetText()) end)
    window.search:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
    UI.Tooltip(window.search, "Search", "Part of a name, or keywords: gear, weapon, armor, consumable, food, "
        .. "trade, reagent, recipe, quest, finished, key, junk, bound, boe, set, upgrade, rare+ or ilvl>50. The rest dims.")

    window.tabBar = CreateFrame("Frame", nil, window)
    window.tabBar.buttons = {}
    window.grid = CreateFrame("Frame", nil, window)
    window.bagBar = createBagBar(window)

    window.free = UI.Text(window, "", "body", "muted")
    window.items = UI.Text(window, "", "body", "muted")
    window.money = UI.Text(window, "", "body")
    window.money:SetPoint("BOTTOMRIGHT", -Px(PAD + 2), Px(7))
    window.money:SetJustifyH("RIGHT")
    -- Font strings take no mouse: these cover the counts for their tooltips.
    local freeHit = CreateFrame("Frame", nil, window)
    freeHit:SetAllPoints(window.free)
    freeHit:EnableMouse(true)
    freeHit:SetScript("OnEnter", freeTooltip)
    freeHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local itemsHit = CreateFrame("Frame", nil, window)
    itemsHit:SetAllPoints(window.items)
    UI.Tooltip(itemsHit, "Items", function() return window.itemsDetail or "" end)
    itemsHit:EnableMouse(true)

    window.slots, window.pool, window.headings = {}, {}, {}
    self:PlaceWindow()
    return window
end

local function slotFor(bag, slot)
    local pool = bags.window.pool
    pool[bag] = pool[bag] or {}
    local button = pool[bag][slot]
    if not button then
        button = bags:CreateSlot(bags.window.grid, bag, slot)
        pool[bag][slot] = button
    end
    return button
end

local function eachPooled(fn)
    for _, slots in pairs(bags.window.pool) do
        for _, button in pairs(slots) do fn(button) end
    end
end

-- Placing the grid -------------------------------------------------------------------------------

-- Places a view's slots (the bags' or the bank's) and returns the height
-- they take. Each group starts a row of its own under its heading; with
-- packGroups, a group of one row goes beside the one before it when both fit.
function bags:PlaceGrid(view)
    local db, slots, n = self.db, view.slots, view.slotCount or 0
    local perRow, size, spacing = db.perRow, Px(db.slotSize), Px(db.spacing)
    local step, headingHeight = size + spacing, Px(db.fontSize + 6)
    local breaks = view.groupBreaks or {}
    for _, heading in ipairs(view.headings) do heading:Hide() end
    local used, bottom, shelf, first = 0, 0, nil, 1
    while first <= n do
        local last = first
        while last < n and not breaks[last + 1] do last = last + 1 end
        local count, group = last - first + 1, breaks[first]
        local columns, heading = count, nil
        if group then
            used = used + 1
            heading = self:Heading(view, used, group)
            columns = math.min(perRow, math.max(count, math.ceil(measure(heading.label:GetStringWidth()) / step)))
        end
        local left, top = 0, first > 1 and bottom + spacing or 0
        if db.packGroups and heading and shelf and count <= perRow and shelf.column + columns <= perRow then
            left, top = shelf.column, shelf.top
        end
        local y = top
        if heading then
            heading:ClearAllPoints()
            heading:SetPoint("TOPLEFT", view.grid, "TOPLEFT", left * step, -top)
            heading:SetSize(math.max(columns * step - spacing, 1), headingHeight)
            heading:Show()
            y = top + headingHeight
        end
        for i = first, last do
            local place = i - first
            slots[i]:ClearAllPoints()
            slots[i]:SetPoint("TOPLEFT", view.grid, "TOPLEFT", (left + place % perRow) * step,
                -(y + math.floor(place / perRow) * step))
        end
        local rows = math.ceil(count / perRow)
        bottom = math.max(bottom, y + rows * step - spacing)
        -- One empty column between neighbors.
        shelf = rows == 1 and { top = top, column = left + columns + 1 } or nil
        first = last + 1
    end
    return bottom
end

-- Layout -----------------------------------------------------------------------------------------

function bags:Layout()
    local window, db = self.window, self.db
    if not window then return end
    local header = math.max(Px(HEADER), measure(window.title:GetStringHeight()) + Px(14),
        measure(window.search:GetHeight()) + Px(8))
    local barShown = window.bagBar:IsShown()
    local footer = math.max(Px(FOOTER), measure(window.money:GetStringHeight()) + Px(12),
        barShown and measure(window.bagBar:GetHeight()) + Px(8) or 0)

    window.bagBar:ClearAllPoints()
    window.bagBar:SetPoint("BOTTOMLEFT", Px(PAD), Px(5))
    window.free:ClearAllPoints()
    if barShown then
        window.free:SetPoint("LEFT", window.bagBar, "RIGHT", Px(GAP * 2), 0)
    else
        window.free:SetPoint("BOTTOMLEFT", Px(PAD + 2), Px(7))
    end
    window.items:ClearAllPoints()
    window.items:SetPoint("LEFT", window.free, "RIGHT", Px(GAP * 2), 0)

    local n, perRow = window.slotCount or 0, db.perRow
    local size, spacing = Px(db.slotSize), Px(db.spacing)
    local gridWidth = perRow * size + (perRow - 1) * spacing
    -- A tab with few items keeps the full width; switching tabs changes only the height.
    local filtered = self.activeTab ~= nil and self.activeTab ~= "all"
    local width = math.max((n > 0 or filtered) and gridWidth + Px(PAD * 2) or 0, minWidth(window))
    local tabs = self:LayoutTabBar(window.tabBar, width - Px(PAD * 2))
    window.tabBar:ClearAllPoints()
    window.tabBar:SetPoint("TOPLEFT", Px(PAD), -header)
    window.grid:ClearAllPoints()
    window.grid:SetPoint("TOPLEFT", Px(PAD), -(header + tabs))
    local gridHeight = self:PlaceGrid(window)
    window.grid:SetSize(math.max(gridWidth, 1), math.max(gridHeight, 1))
    self:HoldTop()
    window:SetSize(width, header + tabs + gridHeight + footer + Px(PAD))
end

-- Building ---------------------------------------------------------------------------------------

-- The full rebuild: scan, order, place. Waits for combat to end.
function bags:Rebuild()
    local window = self.window
    if not window or not self.active then return end
    if inCombat() then
        self.rebuildPending = true
        -- The tab bar is AuroBags' own: it shows the chosen tab at once.
        self:LayoutTabBar(window.tabBar, measure(window:GetWidth()) - Px(PAD * 2))
        return self:UpdateSlots()
    end
    self.rebuildPending = nil
    bags.itemInfoPending = nil
    local scan = bags.Scan(bags.Containers(self.db.showKeyring))
    for _, record in ipairs(scan.records) do
        record.button = slotFor(record.bag, record.slot)
        self:SetSlotKind(record.button, record.kind)
        self:SetCollapsed(record.button, nil)
    end
    local visual = self:VisualOrder(self:FilterRecords(scan.records))
    local slots, shown = window.slots, {}
    for i = #slots, 1, -1 do slots[i] = nil end
    for i, record in ipairs(visual) do
        slots[i] = record.button
        shown[record.button] = true
        if record.collapsed then self:SetCollapsed(record.button, record.collapsed) end
        record.button:Show()
        self:UpdateSlot(record.button, record.info, true)
    end
    -- Removed bags, shrunk bags, the hidden keyring and folded empties.
    eachPooled(function(button) if not shown[button] then button:Hide() end end)
    window.slotCount = #visual
    window.groupBreaks = bags.GroupBreaks(visual)
    self:UpdateBagBar()
    self:UpdateHeader()
    self:Layout()
    self:UpdateFooter()
    -- The bank view (Bank.lua) follows the same contents, tab and order.
    self:RebuildBank()
    -- And so does the view of your other characters (Others.lua).
    self:RefreshOthers()
end

-- Redraws the shown slots where they are.
function bags:UpdateSlots()
    local window = self.window
    if not window then return end
    for _, button in ipairs(window.slots) do self:UpdateSlot(button) end
    self:UpdateHeader()
    self:UpdateBankSlots()
end

function bags:UpdateCooldowns()
    for _, button in ipairs(self.window and self.window.slots or {}) do self:UpdateCooldown(button) end
end

-- One slot's lock changed.
function bags:UpdateBagSlot(bag, slot)
    local window = self.window
    local button = window and window.pool[bag] and window.pool[bag][slot]
    if button and button:IsShown() then self:UpdateSlot(button) end
    self:UpdateBankSlot(bag, slot)
end

-- Sizes and fonts changed.
function bags:Restyle()
    local window = self.window
    if not window or inCombat() then
        self.rebuildPending = true
        return
    end
    eachPooled(function(button) self:StyleSlot(button) end)
    self:Rebuild()
    self:RestyleBank()
end

-- Bag contents changed. The grid is kept built out of combat even while
-- hidden, so a window first opened in combat has its buttons.
function bags:Refresh()
    if not self.window then return end
    if self.window:IsShown() or not inCombat() then self:Rebuild() else self.stale = true end
end

-- Open state -------------------------------------------------------------------------------------

-- Whether Blizzard's own bags are open: their parked frames keep their
-- shown state.
function bags.BlizzardOpen()
    local isOpen = rawget(_G, "IsBagOpen")
    if type(isOpen) ~= "function" then return false end
    local list = {}
    for _, bag in ipairs(bags.BAGS) do list[#list + 1] = bag end
    if bags.KEYRING then list[#list + 1] = bags.KEYRING end
    for _, bag in ipairs(list) do
        local ok, open = pcall(isOpen, bag)
        if ok and open then return true end
    end
    return false
end

function bags:WantShown()
    return self.active and (bags.BlizzardOpen() ~= (self.inverted == true)) or false
end

-- Shows or hides the window to match the open state.
function bags:Sync()
    if not self.active then
        if self.window then self.window:Hide() end
        return
    end
    local want = self:WantShown()
    if want then self:CreateWindow() end
    local window = self.window
    if not window or window:IsShown() == want then return end
    self.syncing = true
    window:SetShown(want)
    self.syncing = nil
end

-- AuroBags' own toggle (the panel readout, /auro bags toggle): shows the
-- opposite of what is shown now, whatever Blizzard's bags do.
function bags:Toggle()
    if not self.active then return false end
    local shown = self.window and self.window:IsShown() or false
    self.inverted = (not shown) ~= bags.BlizzardOpen()
    self:Sync()
    return true
end

function bags:Open()
    if self.window and self.window:IsShown() then return end
    self:Toggle()
end

function bags:Close()
    if self.window and self.window:IsShown() then self:Toggle() end
end

-- Explicit realign (Blizzard opened or closed all bags, a merchant opened):
-- the window follows Blizzard's state again.
function bags:Realign()
    self.inverted = false
    self:Sync()
end

function bags:OnWindowShown()
    if self.stale or self.rebuildPending or (self.window.slotCount or 0) == 0 then
        self.stale = nil
        self:Rebuild()
    else
        self:UpdateSlots()
        self:UpdateCooldowns()
        self:UpdateFooter()
        self:UpdateBagBar()
    end
end

function bags:OnWindowHidden()
    local window = self.window
    self:HideGroupPanel()
    -- Hidden by Escape or another panel: keep the open state in step.
    if not self.syncing and self:WantShown() then self.inverted = not self.inverted end
    if window.search:GetText() ~= "" then window.search:SetText("") end
    window.search:ClearFocus()
    -- Like the search, a tab lasts until the window closes.
    if self.activeTab ~= "all" then
        self.activeTab = "all"
        self.stale = true
    end
    if self.focusBag then self:FocusBag(nil) end
    local newItems = rawget(_G, "C_NewItems")
    if type(newItems) == "table" and type(newItems.RemoveNewItem) == "function" then
        for _, button in ipairs(window.slots) do
            local part = parts[button]
            if part.info then pcall(newItems.RemoveNewItem, part.bag, part.slot) end
        end
    end
end

-- Blizzard's open and close functions, hooked once; the hooks act only while
-- AuroBags is on. An open-all realigns always (Blizzard skips it when a bag
-- is already open). A panel's close-all (CloseAllBags(frame)) realigns only
-- if it closed Blizzard's bags: it does nothing unless that frame opened
-- them. A bare close-all (the backpack toggle with separate bags) is a
-- toggle like the others and is followed.
--
-- A hook only notes what happened; the window follows on the next frame.
-- Blizzard's panels call these from their own OnShow and OnHide (the bank's
-- OnShow opens all bags, then buys a new character's free bank tab with a
-- call only untainted code may make). Nothing of AuroBags runs inside them:
-- shown from there, the window and its item buttons ran in the middle of the
-- bank's OnShow, and the game refused the purchase as AuroBags'.
local FOLLOW = { "ToggleAllBags", "ToggleBackpack", "ToggleBag", "OpenBag", "CloseBag", "OpenBackpack",
    "CloseBackpack", "OpenAllBagsMatchingContext" }
local hooked = false
local realign, closeCheck = false, false

-- The deferred follow: every hook of a frame settles here once.
local function settle()
    local wantRealign, check = realign, closeCheck
    realign, closeCheck = false, false
    if not bags.active then return end
    if wantRealign or (check and not bags.BlizzardOpen()) then
        bags:Realign()
    else
        bags:Sync()
    end
end
bags.SettleBlizzard = settle

local function later()
    if bags.active then bags.handle:Coalesce("sync", settle, 0) end
end

function bags:HookBlizzard()
    if hooked then return end
    local hook = rawget(_G, "hooksecurefunc")
    if type(hook) ~= "function" then return end
    hooked = true
    for _, name in ipairs(FOLLOW) do
        if type(rawget(_G, name)) == "function" then hook(name, later) end
    end
    if type(rawget(_G, "OpenAllBags")) == "function" then
        hook("OpenAllBags", function()
            realign = true
            later()
        end)
    end
    if type(rawget(_G, "CloseAllBags")) == "function" then
        hook("CloseAllBags", function(frame)
            if frame ~= nil then closeCheck = true end
            later()
        end)
    end
end

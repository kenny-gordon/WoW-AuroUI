-- The bank view (BAG-09): an AuroBags window beside Blizzard's bank that
-- shows every purchased tab of the bank Blizzard's bank shows (the
-- character bank or the warband bank) in one grid, on the same item button
-- template as the bags, so clicks, right-click withdrawals and tooltips are
-- Blizzard's own.
--
-- Forever's bank is the tabbed C_Bank bank: character tabs are containers 6
-- to 14, warband tabs 15 to 23. There is no classic bank bag bar or slot
-- purchase; buying tabs and tab settings are protected and stay on
-- Blizzard's bank, which is never opened, closed, hidden, moved or written
-- to here. AuroBags only reads which bank type it shows. The bank's OnShow
-- opens all bags, then buys a new character's free first tab, which the
-- game refuses if addon code ran inside that OnShow: AuroBags never opens
-- the bags from it, and follows Blizzard's open-all a frame later
-- (Window.lua, HookBlizzard).
--
-- Off by default: then Blizzard's bank is exactly as before.
local addonName, bags = ...
local engine = AuroEngine
local UI, Skin, Pixel = engine.UI, engine.Skin, engine.Pixel
local SafeNumber, IsSecret = engine.SafeNumber, engine.IsSecret

local HEADER, FOOTER, PAD, GAP, MIN_WIDTH = 28, 22, 6, 4, 260
local TABS_PER_BANK = 9
local TYPE_CHECK = 0.25

local function Px(n) return Pixel:Px(n) end
local function measure(value) return SafeNumber(value, 0) end

local function enum(group, key, fallback)
    local all = rawget(_G, "Enum")
    local values = type(all) == "table" and all[group]
    local value = type(values) == "table" and values[key]
    return type(value) == "number" and value or fallback
end

bags.BANK_CHARACTER = enum("BankType", "Character", 0)
bags.BANK_ACCOUNT = enum("BankType", "Account", 2)
local FIRST_TAB = {
    [bags.BANK_CHARACTER] = enum("BagIndex", "CharacterBankTab_1", 6),
    [bags.BANK_ACCOUNT] = enum("BagIndex", "AccountBankTab_1", 15),
}

local function bankAPI() return rawget(_G, "C_Bank") or {} end

local function blizzardBank()
    local frame = rawget(_G, "BankFrame")
    return type(frame) == "table" and frame or nil
end

-- The bank type Blizzard's bank shows; the character bank when it says none.
function bags.BankType()
    local frame = blizzardBank()
    if frame and type(frame.GetActiveBankType) == "function" then
        local ok, bankType = pcall(frame.GetActiveBankType, frame)
        if ok and not IsSecret(bankType) and FIRST_TAB[bankType] then return bankType end
    end
    return bags.BANK_CHARACTER
end

-- The purchased tabs of a bank type, in tab order.
function bags.BankContainers(bankType)
    bankType = bankType or bags.BankType()
    local api, list = bankAPI(), {}
    if type(api.CanViewBank) == "function" then
        local ok, can = pcall(api.CanViewBank, bankType)
        if ok and can == false then return list end
    end
    if type(api.FetchPurchasedBankTabIDs) == "function" then
        local ok, ids = pcall(api.FetchPurchasedBankTabIDs, bankType)
        if ok and type(ids) == "table" and not IsSecret(ids) then
            for _, id in ipairs(ids) do
                id = SafeNumber(id)
                if id and bags.SlotCount(id) > 0 then list[#list + 1] = id end
            end
            return list
        end
    end
    local first = FIRST_TAB[bankType] or FIRST_TAB[bags.BANK_CHARACTER]
    for bag = first, first + TABS_PER_BANK - 1 do
        if bags.SlotCount(bag) > 0 then list[#list + 1] = bag end
    end
    return list
end

-- The bank is open: its event, and Blizzard's bank shown.
function bags:BankIsOpen()
    if not self.bankOpen then return false end
    local frame = blizzardBank()
    if not frame or type(frame.IsShown) ~= "function" then return true end
    local ok, shown = pcall(frame.IsShown, frame)
    return ok and shown == true
end

local function inCombat() return bags.InCombat() end

-- The window -------------------------------------------------------------------------------------

-- Beside Blizzard's bank, past its page tabs; anchoring only reads it.
local function place(view)
    if inCombat() then return end
    view:ClearAllPoints()
    local frame = blizzardBank()
    if frame then
        view:SetPoint("TOPLEFT", frame, "TOPRIGHT", Px(44), 0)
    else
        view:SetPoint("TOPLEFT", UIParent, "TOPLEFT", Px(620), -Px(104))
    end
end

-- Switching between the character and warband bank changes no event, so
-- the shown view checks the type a few times a second.
local function watchType(view, elapsed)
    view.sinceCheck = (view.sinceCheck or 0) + (SafeNumber(elapsed, 0))
    if view.sinceCheck < TYPE_CHECK then return end
    view.sinceCheck = 0
    if bags.BankType() ~= view.bankType then bags:RebuildBank() end
end

local function bankTooltip()
    return "Every purchased tab of the bank Blizzard's bank shows. Switch between your bank and the "
        .. "warband bank, buy tabs and change tab settings in Blizzard's bank."
end

function bags:CreateBankView()
    if self.bankView then return self.bankView end
    local view = CreateFrame("Frame", "AuroBagsBankFrame", UIParent)
    self.bankView = view
    engine.Appearance:SetOwner(view, addonName)
    view:SetFrameStrata("MEDIUM")
    view:SetToplevel(true)
    view:SetClampedToScreen(true)
    view:EnableMouse(true)
    view:SetSize(Px(MIN_WIDTH), Px(HEADER + FOOTER))
    view:Hide()
    Skin:Flat(view, "window", "border")
    Skin:Shadow(view)
    view:SetScript("OnUpdate", watchType)

    view.title = UI.Text(view, "Bank", "heading", "accent")
    view.title:SetPoint("TOPLEFT", Px(PAD + 2), -Px(8))
    local titleHit = CreateFrame("Frame", nil, view)
    titleHit:SetAllPoints(view.title)
    titleHit:EnableMouse(true)
    UI.Tooltip(titleHit, function() return view.title:GetText() end, bankTooltip)

    -- Hides this view only; Blizzard's bank stays open.
    view.close = UI.CloseButton(view, 20, function() bags:HideBankView() end)
    view.close:SetPoint("TOPRIGHT", -Px(4), -Px(4))
    UI.Tooltip(view.close, "Close", "Hides this view until the bank next opens. Blizzard's bank stays open.")

    view.take = UI.Button(view, "Take", 44, 20, function() bags:MoveShown("out") end)
    view.take:SetPoint("RIGHT", view.close, "LEFT", -Px(GAP), 0)
    UI.Tooltip(view.take, "Take shown items", "Moves the bank items your search or bag tab shows into your "
        .. "bags, one at a time. Not in combat. Also /auro bags withdraw.")
    view.deposit = UI.Button(view, "Deposit", 56, 20, function() bags:MoveShown("in") end)
    view.deposit:SetPoint("RIGHT", view.take, "LEFT", -Px(GAP), 0)
    UI.Tooltip(view.deposit, "Deposit shown items", "Moves the bag items your search or bag tab shows into "
        .. "this bank, one at a time. Not in combat. Also /auro bags deposit.")
    view.restock = UI.Button(view, "Restock", 56, 20, function() bags:Restock() end)
    view.restock:SetPoint("RIGHT", view.deposit, "LEFT", -Px(GAP), 0)
    UI.Tooltip(view.restock, "Restock", function()
        return string.format("Takes items from this bank until your bags hold the counts on your restock list "
            .. "(%d %s). Set them with /auro bags restock <item> <count>.", bags:RestockCount(),
            bags:RestockCount() == 1 and "item" or "items")
    end)

    view.grid = CreateFrame("Frame", nil, view)
    view.free = UI.Text(view, "", "body", "muted")
    view.free:SetPoint("BOTTOMLEFT", Px(PAD + 2), Px(7))
    view.note = UI.Text(view, "Buy tabs in Blizzard's bank", "body", "muted")
    view.note:SetPoint("BOTTOMRIGHT", -Px(PAD + 2), Px(7))
    view.note:SetJustifyH("RIGHT")

    view.slots, view.pool, view.slotCount = {}, {}, 0
    return view
end

local function slotFor(view, bag, slot)
    view.pool[bag] = view.pool[bag] or {}
    local button = view.pool[bag][slot]
    if not button then
        button = bags:CreateSlot(view.grid, bag, slot)
        view.pool[bag][slot] = button
    end
    return button
end

local function eachPooled(view, fn)
    for _, slots in pairs(view.pool) do
        for _, button in pairs(slots) do fn(button) end
    end
end

local function minWidth(view)
    local header = measure(view.title:GetStringWidth()) + measure(view.close:GetWidth())
        + measure(view.take:GetWidth()) + measure(view.deposit:GetWidth()) + Px(PAD * 2 + GAP * 4 + 8)
    if view.restock:IsShown() then header = header + measure(view.restock:GetWidth()) + Px(GAP) end
    local footer = measure(view.free:GetStringWidth()) + measure(view.note:GetStringWidth()) + Px(PAD * 2 + 24)
    return math.max(Px(MIN_WIDTH), header, footer)
end

local function layout(view)
    local db = bags.db
    local header = math.max(Px(HEADER), measure(view.title:GetStringHeight()) + Px(14))
    local footer = math.max(Px(FOOTER), measure(view.free:GetStringHeight()) + Px(12))
    local n, perRow = view.slotCount, db.perRow
    local size, spacing = Px(db.slotSize), Px(db.spacing)
    local gridWidth = perRow * size + (perRow - 1) * spacing
    local width = math.max(gridWidth + Px(PAD * 2), minWidth(view))
    view.grid:ClearAllPoints()
    view.grid:SetPoint("TOPLEFT", Px(PAD), -header)
    for i = 1, n do
        local button = view.slots[i]
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", view.grid, "TOPLEFT", ((i - 1) % perRow) * (size + spacing),
            -math.floor((i - 1) / perRow) * (size + spacing))
    end
    local rows = math.ceil(n / perRow)
    local gridHeight = n > 0 and rows * size + (rows - 1) * spacing or 0
    view.grid:SetSize(math.max(gridWidth, 1), math.max(gridHeight, 1))
    view:SetSize(width, header + gridHeight + footer + Px(PAD))
end

-- Building ---------------------------------------------------------------------------------------

-- Scan, order (the bags' order, tab and compact settings), place. Buttons are
-- made out of combat only; in combat the grid is redrawn in place.
function bags:RebuildBank()
    local view = self.bankView
    if not view or not view:IsShown() or not self.active then return end
    if inCombat() then
        self.bankPending = true
        return self:UpdateBankSlots()
    end
    self.bankPending = nil
    local bankType = bags.BankType()
    view.bankType = bankType
    view.title:SetText(bankType == bags.BANK_ACCOUNT and "Warband bank" or "Bank")
    local scan = bags.Scan(bags.BankContainers(bankType))
    for _, record in ipairs(scan.records) do
        record.button = slotFor(view, record.bag, record.slot)
        self:SetSlotKind(record.button, nil)
        self:SetCollapsed(record.button, nil)
    end
    local visual = self:VisualOrder(self:FilterRecords(scan.records))
    local slots, shown = view.slots, {}
    for i = #slots, 1, -1 do slots[i] = nil end
    for i, record in ipairs(visual) do
        slots[i] = record.button
        shown[record.button] = true
        if record.collapsed then self:SetCollapsed(record.button, record.collapsed) end
        record.button:Show()
        self:UpdateSlot(record.button, record.info, true)
    end
    eachPooled(view, function(button) if not shown[button] then button:Hide() end end)
    view.slotCount = #visual
    view.free:SetText(string.format("%d/%d free", scan.free, scan.total))
    view.restock:SetShown(self:RestockCount() > 0)
    layout(view)
end

-- Redraws the shown bank slots where they are (search, locks, combat).
function bags:UpdateBankSlots()
    local view = self.bankView
    if not view or not view:IsShown() then return end
    for i = 1, view.slotCount do self:UpdateSlot(view.slots[i]) end
end

function bags:UpdateBankSlot(bag, slot)
    local view = self.bankView
    local button = view and view:IsShown() and view.pool[bag] and view.pool[bag][slot]
    if button and button:IsShown() then self:UpdateSlot(button) end
end

-- Sizes and fonts changed.
function bags:RestyleBank()
    local view = self.bankView
    if not view then return end
    if inCombat() then
        self.bankPending = true
        return
    end
    eachPooled(view, function(button) self:StyleSlot(button) end)
    self:RebuildBank()
end

-- Showing ----------------------------------------------------------------------------------------

function bags:ShowBankView()
    if not self.active or not self.db.bankView or not self:BankIsOpen() then return false end
    local view = self:CreateBankView()
    place(view)
    view.sinceCheck = 0
    view:Show()
    self:RebuildBank()
    return true
end

function bags:HideBankView()
    if self.bankView then self.bankView:Hide() end
end

-- BANKFRAME_OPENED and BANKFRAME_CLOSED.
function bags:BankOpened()
    self.bankOpen = true
    self:ShowBankView()
    if self.active and self.db.restock and self:RestockCount() > 0 then
        -- The bank's contents arrive with the event; give them a moment.
        self.handle:After(0.5, function() bags:Restock(true) end)
    end
end

function bags:BankClosed()
    self.bankOpen = false
    self:StopMoves()
    self:HideBankView()
end

-- The setting changed, or the module turned on or off.
function bags:ApplyBank()
    if self.active and self.db.bankView and self:BankIsOpen() then
        if not (self.bankView and self.bankView:IsShown()) then return self:ShowBankView() end
        self:RebuildBank()
    else
        self:HideBankView()
    end
end

-- After combat: rebuilds that waited.
function bags:BankAfterCombat()
    local view = self.bankView
    if not view or not view:IsShown() then return end
    if self.bankPending then self:RestyleBank() end
    place(view)
end

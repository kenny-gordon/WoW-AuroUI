-- AuroBags' view of your other characters' bags and bank (BAG-16).
--
-- AuroAlts records every character's bags and bank and publishes them as
-- "altInventories" while it is on; AuroBags reads them, never writes them,
-- and keeps no copy of its own. The view is a read-only grid of what each
-- character held when last seen, with a search, in the bags' own groups,
-- order and slot size. Without AuroAlts the
-- Alts button says how to turn it on.
local addonName, bags = ...
local engine = AuroEngine
local UI, Skin, Media, Pixel = engine.UI, engine.Skin, engine.Media, engine.Pixel
local SafeNumber = engine.SafeNumber

local PAD, TOP, BOTTOM, SCROLLBAR = 12, 90, 12, 12
local PICKER_MIN, SOURCE_WIDTH = 170, 90
local SOURCES = { { value = "bags", label = "Bags" }, { value = "bank", label = "Bank" } }
local view = { key = nil, source = "bags", search = "" }
bags.othersView = view

-- The characters AuroAlts knows, and its item lookup; nil while it is off.
function bags.OtherCharacters()
    local provider = engine.Layout:GetShared("altInventories")
    if type(provider) ~= "function" then return nil end
    local ok, list, meta = pcall(provider)
    if not ok or type(list) ~= "table" then return nil end
    return list, meta
end

local function current(list)
    for _, char in ipairs(list) do
        if char.key == view.key then return char end
    end
    view.key = list[1] and list[1].key or nil
    return list[1]
end

-- Puts records in the bags' order and groups. AuroAlts keeps totals, not
-- slots, so bag order is by type here, and grouped by bag is by kind.
local function arrange(records)
    local db = bags.db
    local order = db.compact and db.order ~= "bag" and db.order or "type"
    bags.SortRecords(records, order)
    if db.compact and db.group ~= "none" then bags:GroupByKind(records) end
end

-- The shown character's items: { itemID, count, name, icon, quality, group },
-- arranged like the bags and filtered by the search.
function bags.OtherItems()
    local list, meta = bags.OtherCharacters()
    if not list then return nil end
    local char = current(list)
    if not char then return {}, nil end
    local held = char[view.source] or {}
    local records = {}
    local search = view.search:lower()
    for itemID, count in pairs(held) do
        if type(itemID) == "number" and type(count) == "number" and count > 0 then
            local name, icon, quality = "Item " .. itemID, 134400, 1
            if type(meta) == "function" then
                local ok, n, i, q = pcall(meta, itemID)
                if ok then name, icon, quality = n or name, i or icon, q or quality end
            end
            if search == "" or name:lower():find(search, 1, true) then
                records[#records + 1] = { info = { itemID = itemID, stackCount = count, itemName = name,
                    iconFileID = icon, quality = quality, hyperlink = "item:" .. itemID } }
            end
        end
    end
    arrange(records)
    local items = {}
    for _, record in ipairs(records) do
        local info = record.info
        items[#items + 1] = { itemID = info.itemID, count = info.stackCount, name = info.itemName,
            icon = info.iconFileID, quality = info.quality, group = record.group }
    end
    return items, char
end

-- Window -----------------------------------------------------------------------------------------

local window

local function choices()
    local list = bags.OtherCharacters() or {}
    local result = {}
    for _, char in ipairs(list) do
        result[#result + 1] = { value = char.key, label = char.name .. (char.level and (" (" .. char.level .. ")") or "") }
    end
    return result
end

local function textWidth(label)
    local width = label.GetUnboundedStringWidth and label:GetUnboundedStringWidth() or label:GetStringWidth()
    return SafeNumber(width, 0)
end

local function slotTooltip(button)
    if not button.itemID then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(button.itemID) else GameTooltip:SetText(button.name) end
    GameTooltip:AddLine(button.count .. " held", 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

local function slot(i)
    local button = window.slots[i]
    if button then return button end
    button = CreateFrame("Button", nil, window.grid)
    Skin:Flat(button, "surface", "border")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", 1, -1)
    button.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    Media:CropIcon(button.icon)
    button.countText = button:CreateFontString(nil, "OVERLAY")
    button.countText:SetPoint("BOTTOMRIGHT", -2, 2)
    button:SetScript("OnEnter", slotTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    window.slots[i] = button
    return button
end

function bags:RefreshOthers()
    if not window or not window:IsShown() then return end
    window.character:Refresh()
    window.source:Refresh()
    local items, char = bags.OtherItems()
    for _, button in ipairs(window.slots) do button:Hide() end
    if not items then
        window.note:SetText("Turn on AuroAlts to see your other characters' bags: /auro enable alts.")
        items = {}
    elseif not char then
        window.note:SetText("No other characters yet. Log in on each one with AuroAlts on.")
    else
        local seen = view.source == "bank" and char.bankSeen or char.seen
        window.note:SetText((#items == 0 and "Nothing recorded here" or (#items .. " kinds of item"))
            .. (seen and (", as of " .. date("%Y-%m-%d", math.floor(seen))) or "")
            .. (view.source == "bank" and not char.bankSeen and ". Open the bank on that character once." or "."))
    end
    local db = bags.db
    local size, spacing = Pixel:Px(db.slotSize), Pixel:Px(db.spacing)
    for i, item in ipairs(items) do
        local button = slot(i)
        button:SetSize(size, size)
        Media:SetNumberFont(button.countText, db.fontSize, "OUTLINE")
        button.icon:SetTexture(item.icon)
        button.countText:SetText(item.count > 1 and tostring(item.count) or "")
        button.itemID, button.name, button.count = item.itemID, item.name, item.count
        local r, g, b = bags.QualityColor(SafeNumber(item.quality, 1))
        if SafeNumber(item.quality, 1) ~= 1 then Skin:SetBorderColor(button, r, g, b, 1) else Skin:SetBorderColor(button, nil) end
        button:Show()
    end
    window.slotCount, window.groupBreaks = #items, bags.GroupBreaks(items)
    local height = math.max(bags:PlaceGrid(window), size)
    local gridWidth = db.perRow * (size + spacing) - spacing
    window.grid:SetHeight(height)
    -- Room for the longest name in the picker, and for a search beside the title.
    local picker = PICKER_MIN
    for _, choice in ipairs(choices()) do
        window.measure:SetText(choice.label)
        picker = math.max(picker, math.ceil(textWidth(window.measure)) + 44)
    end
    window.character:SetWidth(picker)
    window:SetWidth(PAD * 2 + math.max(gridWidth + SCROLLBAR, picker + 6 + SOURCE_WIDTH,
        math.ceil(textWidth(window.title)) + 180))
    -- Long lists scroll.
    local most = math.max(200, SafeNumber(UIParent:GetHeight(), 768) * 0.7)
    window:SetHeight(math.min(TOP + height + BOTTOM, most))
    window.area:Update()
    window.count = #items
end

local function build()
    if window then return window end
    window = UI.Window("AuroBagsAlts", 400, 200, "Other characters", "HIGH")
    engine.Appearance:SetOwner(window, addonName)
    window.slots, window.headings = {}, {}
    window.measure = UI.Text(window, "")
    window.measure:Hide()
    window.character = UI.Cycle(window, PICKER_MIN, 22, choices, function() return view.key end, function(value)
        view.key = value
        bags:RefreshOthers()
    end)
    window.character:SetPoint("TOPLEFT", PAD, -42)
    window.source = UI.Cycle(window, SOURCE_WIDTH, 22, SOURCES, function() return view.source end, function(value)
        view.source = value
        bags:RefreshOthers()
    end)
    window.source:SetPoint("LEFT", window.character, "RIGHT", 6, 0)
    window.search = UI.SearchBox(window, 90, 22, "Search")
    -- Beside the title, as in the bags.
    window.title:ClearAllPoints()
    window.title:SetPoint("TOPLEFT", 16, -12)
    window.search:SetPoint("LEFT", window.title, "RIGHT", 12, 0)
    window.search:SetPoint("RIGHT", window.close, "LEFT", -6, 0)
    window.search:HookScript("OnTextChanged", function(box)
        view.search = box:GetText() or ""
        bags:RefreshOthers()
    end)
    window.note = UI.Text(window, "", "small", "muted")
    window.note:SetPoint("TOPLEFT", PAD, -70)
    window.note:SetPoint("RIGHT", -PAD, 0)
    window.area = UI.ScrollArea(window)
    window.area:SetPoint("TOPLEFT", PAD, -TOP)
    window.area:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
    window.grid = window.area.content
    window:SetScript("OnShow", function() bags:RefreshOthers() end)
    bags.othersWindow = window
    return window
end

-- Opens the view, on the named character when given (part of the name).
function bags:ShowOthers(name)
    build()
    if type(name) == "string" and name ~= "" then
        for _, char in ipairs(bags.OtherCharacters() or {}) do
            if char.key:lower():find(name:lower(), 1, true) then view.key = char.key break end
        end
    end
    window:Show()
    bags:RefreshOthers()
    return window
end

function bags:ToggleOthers()
    if window and window:IsShown() then window:Hide() else self:ShowOthers() end
end

function bags:HideOthers()
    if window then window:Hide() end
end

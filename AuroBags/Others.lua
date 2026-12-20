-- AuroBags' view of your other characters' bags and bank (BAG-16).
--
-- AuroAlts records every character's bags and bank and publishes them as
-- "altInventories" while it is on; AuroBags reads them, never writes them,
-- and keeps no copy of its own. The view is a read-only grid of what each
-- character held when last seen, by type, with a search. Without AuroAlts the
-- Alts button says how to turn it on.
local addonName, bags = ...
local engine = AuroEngine
local UI, Skin, Media, Pixel = engine.UI, engine.Skin, engine.Media, engine.Pixel
local SafeNumber = engine.SafeNumber

local SIZE, GAP, PER_ROW, PAD = 32, 2, 10, 12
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

-- The shown character's items: { itemID, count, name, icon, quality }, by
-- type then name, filtered by the search.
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
                    iconFileID = icon, quality = quality } }
            end
        end
    end
    bags.SortByType(records)
    local items = {}
    for _, record in ipairs(records) do
        local info = record.info
        items[#items + 1] = { itemID = info.itemID, count = info.stackCount, name = info.itemName,
            icon = info.iconFileID, quality = info.quality }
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
    Media:SetNumberFont(button.countText, 11, "OUTLINE")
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
    local size = Pixel:Px(SIZE)
    for i, item in ipairs(items) do
        local button = slot(i)
        button:SetSize(size, size)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", ((i - 1) % PER_ROW) * (size + GAP), -math.floor((i - 1) / PER_ROW) * (size + GAP))
        button.icon:SetTexture(item.icon)
        button.countText:SetText(item.count > 1 and tostring(item.count) or "")
        button.itemID, button.name, button.count = item.itemID, item.name, item.count
        local r, g, b = bags.QualityColor(SafeNumber(item.quality, 1))
        if SafeNumber(item.quality, 1) ~= 1 then Skin:SetBorderColor(button, r, g, b, 1) else Skin:SetBorderColor(button, nil) end
        button:Show()
    end
    local rows = math.max(1, math.ceil(#items / PER_ROW))
    window.grid:SetSize(PER_ROW * (size + GAP), rows * (size + GAP))
    window:SetHeight(110 + math.min(rows, 12) * (size + GAP))
    window.count = #items
end

local function build()
    if window then return window end
    window = UI.Window("AuroBagsAlts", PAD * 2 + PER_ROW * (SIZE + GAP), 200, "Other characters", "HIGH")
    engine.Appearance:SetOwner(window, addonName)
    window.slots = {}
    window.character = UI.Cycle(window, 170, 22, choices, function() return view.key end, function(value)
        view.key = value
        bags:RefreshOthers()
    end)
    window.character:SetPoint("TOPLEFT", PAD, -42)
    window.source = UI.Cycle(window, 90, 22, SOURCES, function() return view.source end, function(value)
        view.source = value
        bags:RefreshOthers()
    end)
    window.source:SetPoint("LEFT", window.character, "RIGHT", 6, 0)
    window.search = UI.SearchBox(window, 90, 22, "Search")
    window.search:SetPoint("LEFT", window.source, "RIGHT", 6, 0)
    window.search:SetPoint("RIGHT", -PAD, 0)
    window.search:HookScript("OnTextChanged", function(box)
        view.search = box:GetText() or ""
        bags:RefreshOthers()
    end)
    window.note = UI.Text(window, "", "small", "muted")
    window.note:SetPoint("TOPLEFT", PAD, -70)
    window.note:SetPoint("RIGHT", -PAD, 0)
    window.grid = CreateFrame("Frame", nil, window)
    window.grid:SetPoint("TOPLEFT", PAD, -90)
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

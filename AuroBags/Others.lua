-- AuroBags' look at your other characters' things (BAG-16).
--
-- AuroAlts records every character's bags, bank, worn gear and mail and
-- publishes them as "altInventories" while it is on; AuroBags reads them,
-- never writes them, and keeps no copy of its own. The window lists the
-- characters beside a read-only grid of what one of them, or all of them
-- together, held when last seen, in the bags' own groups, order and slot
-- size. A search covers every character: the list counts each one's matches.
-- AuroAlts' own window has the rest; "Open in Alts" goes there. Without
-- AuroAlts the Alts button says how to turn it on.
local addonName, bags = ...
local engine = AuroEngine
local UI, Skin, Media, Pixel = engine.UI, engine.Skin, engine.Media, engine.Pixel
local SafeNumber = engine.SafeNumber

local PAD, TOP, BOTTOM, SCROLLBAR = 12, 90, 12, 12
local ROW, MOST_ROWS, LIST_MIN, LIST_MAX, GAP = 22, 14, 130, 220, 10
local PLACE_WIDTH, OPEN_WIDTH = 110, 90
local ALL = "ALL"
local PLACES = { "bags", "bank", "equipped", "mail" }
local SOURCES = { { value = "all", label = "Everywhere" }, { value = "bags", label = "Bags" },
    { value = "bank", label = "Bank" }, { value = "equipped", label = "Worn" }, { value = "mail", label = "Mail" } }
local view = { key = ALL, source = "all", search = "" }
bags.othersView = view

-- The characters AuroAlts knows, its item lookup, and what opens its own
-- window on a character; nil while it is off.
function bags.OtherCharacters()
    local provider = engine.Layout:GetShared("altInventories")
    if type(provider) ~= "function" then return nil end
    local ok, list, meta, open = pcall(provider)
    if not ok or type(list) ~= "table" then return nil end
    return list, meta, open
end

-- The shown character, or nil for all of them.
local function current(list)
    for _, char in ipairs(list) do
        if char.key == view.key then return char end
    end
    view.key = ALL
end

-- Puts records in the bags' order and groups. AuroAlts keeps totals, not
-- slots, so bag order is by type here, and grouped by bag is by kind.
local function arrange(records)
    local db = bags.db
    local order = db.compact and db.order ~= "bag" and db.order or "type"
    bags.SortRecords(records, order)
    if db.compact and db.group ~= "none" then bags:GroupByKind(records) end
end

-- Adds a character's items in the chosen place to counts (itemID -> count).
local function addHeld(char, counts)
    for _, place in ipairs(PLACES) do
        if view.source == "all" or view.source == place then
            for itemID, count in pairs(type(char[place]) == "table" and char[place] or {}) do
                if type(itemID) == "number" and type(count) == "number" and count > 0 then
                    counts[itemID] = (counts[itemID] or 0) + count
                end
            end
        end
    end
    return counts
end

-- What the window shows: the items { itemID, count, name, icon, quality,
-- group }, arranged like the bags and filtered by the search; the character
-- they belong to (nil for all); the characters; and how many matching items
-- each has (key -> count).
function bags.OtherItems()
    local list, meta = bags.OtherCharacters()
    if not list then return nil end
    local char = current(list)
    local search = view.search:lower()
    local known, held, matches = {}, {}, {}
    -- An item's record when the search finds it, else false.
    local function record(itemID)
        if known[itemID] == nil then
            local name, icon, quality = "Item " .. itemID, 134400, 1
            if type(meta) == "function" then
                local ok, n, i, q = pcall(meta, itemID)
                if ok then name, icon, quality = n or name, i or icon, q or quality end
            end
            known[itemID] = (search == "" or name:lower():find(search, 1, true) ~= nil) and { info = {
                itemID = itemID, stackCount = 0, itemName = name, iconFileID = icon, quality = quality,
                hyperlink = "item:" .. itemID } }
        end
        return known[itemID]
    end
    for _, other in ipairs(list) do
        matches[other.key] = 0
        for itemID, count in pairs(addHeld(other, {})) do
            if record(itemID) then
                matches[other.key] = matches[other.key] + count
                if not char or char == other then held[itemID] = (held[itemID] or 0) + count end
            end
        end
    end
    local records = {}
    for itemID, count in pairs(held) do
        local found = record(itemID)
        found.info.stackCount = count
        records[#records + 1] = found
    end
    arrange(records)
    local items = {}
    for _, entry in ipairs(records) do
        local info = entry.info
        items[#items + 1] = { itemID = info.itemID, count = info.stackCount, name = info.itemName,
            icon = info.iconFileID, quality = info.quality, group = entry.group }
    end
    return items, char, list, matches
end

-- Window -----------------------------------------------------------------------------------------

local window

local function textWidth(label)
    local width = label.GetUnboundedStringWidth and label:GetUnboundedStringWidth() or label:GetStringWidth()
    return SafeNumber(width, 0)
end

local function slotTooltip(button)
    if not button.itemID then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    -- AuroAlts adds who holds it and where; see fullAltCounts below.
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(button.itemID) else GameTooltip:SetText(button.name) end
    GameTooltip:Show()
end

local function slot(i)
    local button = window.slots[i]
    if button then return button end
    button = CreateFrame("Button", nil, window.grid)
    -- Asks AuroAlts' item tooltip for every character, whatever its settings.
    button.fullAltCounts = true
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

local function classColor(class)
    local colors = rawget(_G, "RAID_CLASS_COLORS")
    local color = type(class) == "string" and type(colors) == "table" and colors[class]
    if type(color) == "table" then return color.r, color.g, color.b end
    return 0.8, 0.8, 0.8
end

local function day(seen) return date("%Y-%m-%d", math.floor(seen)) end

local function recorded(char, place)
    return SafeNumber(char[place .. "Seen"]) ~= nil or next(char[place] or {}) ~= nil
end

-- What the open places leave out, so an empty grid is not taken for nothing held.
local function missing(char)
    local names = {}
    for _, place in ipairs({ "bank", "mail" }) do
        if (view.source == "all" or view.source == place) and not recorded(char, place) then
            names[#names + 1] = place
        end
    end
    if #names > 0 then return table.concat(names, " and ") .. " not recorded yet" end
end

local function personTooltip(tooltip, char)
    local r, g, b = classColor(char.class)
    tooltip:SetText(char.key, r, g, b)
    if char.level then tooltip:AddLine("Level " .. char.level, 0.8, 0.8, 0.8) end
    if SafeNumber(char.seen) then tooltip:AddLine("Last seen " .. day(char.seen), 0.8, 0.8, 0.8) end
    for _, place in ipairs({ "bank", "mail" }) do
        if not recorded(char, place) then
            tooltip:AddLine((place == "bank" and "Open the bank" or "Open a mailbox")
                .. " on this character once to see it here.", 0.6, 0.6, 0.6, true)
        end
    end
end

-- The list beside the grid. While searching it counts each character's
-- matches in place of the level, and greys the ones without any.
local function refreshPeople(list, matches)
    local searching, total, rows = view.search ~= "", 0, {}
    local function add(key, name, detail, class, tooltip)
        rows[#rows + 1] = { key = key, name = name, detail = detail, class = class, selected = view.key == key,
            dim = searching and detail == "0", tooltip = tooltip,
            onClick = function() view.key = key bags:RefreshOthers() end }
    end
    for _, char in ipairs(list) do total = total + matches[char.key] end
    add(ALL, "All characters", tostring(searching and total or #list))
    for _, char in ipairs(list) do
        add(char.key, char.name, tostring(searching and matches[char.key] or char.level or ""), char.class,
            function(tooltip) personTooltip(tooltip, char) end)
    end
    local width = LIST_MIN
    for _, row in ipairs(rows) do
        window.measure:SetText(row.name .. "  " .. row.detail)
        width = math.max(width, math.ceil(textWidth(window.measure)) + 32)
    end
    -- A little spare height, so rounding never hides the last row.
    local height = math.min(#rows, MOST_ROWS) * ROW + 2
    width = math.min(LIST_MAX, width)
    window.people.frame:SetSize(width, height)
    window.people:SetItems(rows, true)
    return width, height
end

function bags:RefreshOthers()
    if not window or not window:IsShown() then return end
    local items, char, list, matches = bags.OtherItems()
    for _, button in ipairs(window.slots) do button:Hide() end
    window.source:Refresh()
    local _, _, open = bags.OtherCharacters()
    window.open:SetShown(type(open) == "function")
    if not items then
        window.note:SetText("Turn on AuroAlts to see your other characters' things: /auro enable alts.")
        items, list, matches = {}, {}, {}
    elseif #list == 0 then
        window.note:SetText("No other characters yet. Log in on each one with AuroAlts on.")
    elseif #items == 0 and view.search ~= "" then
        window.note:SetText("Nothing matches \"" .. view.search .. "\".")
    else
        local parts = { #items == 0 and "Nothing here" or (#items .. (#items == 1 and " kind of item" or " kinds of item")) }
        if char then
            if SafeNumber(char.seen) then parts[#parts + 1] = "last seen " .. day(char.seen) end
            parts[#parts + 1] = missing(char)
        end
        window.note:SetText(table.concat(parts, ", ") .. ".")
    end
    local listWidth, listHeight = refreshPeople(list, matches)
    local db = bags.db
    local size, spacing = Pixel:Px(db.slotSize), Pixel:Px(db.spacing)
    for i, item in ipairs(items) do
        local button = slot(i)
        button:SetSize(size, size)
        Media:SetNumberFont(button.countText, db.fontSize, "OUTLINE")
        button.icon:SetTexture(item.icon)
        button.countText:SetText(item.count > 1 and tostring(item.count) or "")
        button.itemID, button.name = item.itemID, item.name
        local r, g, b = bags.QualityColor(SafeNumber(item.quality, 1))
        if SafeNumber(item.quality, 1) ~= 1 then Skin:SetBorderColor(button, r, g, b, 1) else Skin:SetBorderColor(button, nil) end
        button:Show()
    end
    window.slotCount, window.groupBreaks = #items, bags.GroupBreaks(items)
    local height = math.max(bags:PlaceGrid(window), size)
    local gridWidth = db.perRow * (size + spacing) - spacing
    window.grid:SetHeight(height)
    -- Room for the search beside the title.
    window:SetWidth(PAD * 2 + math.max(listWidth + GAP + gridWidth + SCROLLBAR, PLACE_WIDTH + GAP + OPEN_WIDTH,
        math.ceil(textWidth(window.title)) + 180))
    window.area:SetPoint("TOPLEFT", PAD + listWidth + GAP, -TOP)
    -- Long lists scroll.
    local most = math.max(200, SafeNumber(UIParent:GetHeight(), 768) * 0.7)
    window:SetHeight(math.min(TOP + math.max(height, listHeight) + BOTTOM, math.max(most, TOP + listHeight + BOTTOM)))
    window.area:Update()
    window.count = #items
end

local function buildPerson(row)
    row.detail = UI.Text(row, "", "small", "muted")
    row.detail:SetPoint("RIGHT", -6, 0)
    row.name = UI.Text(row, "", "label")
    row.name:SetPoint("LEFT", 8, 0)
    row.name:SetPoint("RIGHT", row.detail, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
end

local function fillPerson(row, item)
    row.name:SetText(item.name)
    row.detail:SetText(item.detail)
    if item.class then row.name:SetTextColor(classColor(item.class)) else Skin:Text(row.name, "text") end
    row:SetAlpha(item.dim and 0.4 or 1)
end

local function build()
    if window then return window end
    window = UI.Window("AuroBagsAlts", 400, 200, "Other characters", "HIGH")
    engine.Appearance:SetOwner(window, addonName)
    window.slots, window.headings = {}, {}
    window.measure = UI.Text(window, "", "label")
    window.measure:Hide()
    window.source = UI.Cycle(window, PLACE_WIDTH, 22, SOURCES, function() return view.source end, function(value)
        view.source = value
        bags:RefreshOthers()
    end)
    window.source:SetPoint("TOPLEFT", PAD, -42)
    window.open = UI.Button(window, "Open in Alts", OPEN_WIDTH, 22, function()
        local _, _, open = bags.OtherCharacters()
        if type(open) == "function" then open(view.key, view.search, view.source) end
    end)
    window.open:SetPoint("TOPRIGHT", -PAD, -42)
    UI.Tooltip(window.open, "Open in Alts", "The same items as a sortable list in AuroAlts, next to gold, professions, "
        .. "cooldowns and lockouts.")
    window.search = UI.SearchBox(window, 90, 22, "Search every character")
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
    window.people = engine.List.Create(window, { rowHeight = ROW, empty = "", build = buildPerson, fill = fillPerson })
    window.people.frame:SetPoint("TOPLEFT", PAD, -TOP)
    window.area = UI.ScrollArea(window)
    window.area:SetPoint("TOPLEFT", PAD + LIST_MIN + GAP, -TOP)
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

-- Search and filter tabs (BAG-02, BAG-03).
--
-- A query is a few words. Keywords such as "gear", "junk", "rare+" or
-- "ilvl>50" test the item; any other word must appear in its name. A typed
-- search dims what does not match; a tab is a saved query that hides it.
-- Plain words go to Blizzard's own search (C_Container.SetItemSearch, which
-- knows item types and slots) and fall back to names; keyword searches use
-- AuroBags' matcher and clear Blizzard's.
local _, bags = ...
local engine = AuroEngine
local UI, Skin, Pixel = engine.UI, engine.Skin, engine.Pixel
local SafeNumber = engine.SafeNumber
local function measure(value) return SafeNumber(value, 0) end

-- Keywords ---------------------------------------------------------------------------------------

local function isClass(...)
    local wanted = {}
    for _, id in ipairs({ ... }) do wanted[id] = true end
    return function(info)
        local class = bags.ItemClass(info)
        return class ~= nil and wanted[class.class] == true
    end
end

-- English words; the item data behind them is the same on every client.
local KEYWORDS = {
    junk = function(info) return bags:IsJunk(info) end,
    gear = isClass(2, 4), weapon = isClass(2), armor = isClass(4), consumable = isClass(0),
    trade = isClass(7), reagent = isClass(5), recipe = isClass(9), ammo = isClass(6),
    container = isClass(1, 11), key = isClass(13), misc = isClass(15),
    quest = function(info, bag, slot)
        local class = bags.ItemClass(info)
        if class and class.class == 12 then return true end
        return bag ~= nil and slot ~= nil and bags.QuestInfo(bag, slot) ~= nil
    end,
    finished = function(info, bag, slot) return bags.QuestLeftover(info, bag, slot) ~= nil end,
    bound = function(info) return info.isBound == true end,
    boe = function(info) return info.isBound ~= true and bags.BindType(info) == 2 end,
    set = function(_, bag, slot) return bag ~= nil and slot ~= nil and bags.EquipmentSets(bag, slot) ~= nil end,
}
KEYWORDS.food = function(info) return bags.IsFood(info) end
KEYWORDS.drink = KEYWORDS.food
KEYWORDS.upgrade = function(info) return bags.UpgradeOver(info) ~= nil end
KEYWORDS.upgrades = KEYWORDS.upgrade
KEYWORDS.consumables, KEYWORDS.weapons, KEYWORDS.keys, KEYWORDS.bags, KEYWORDS.sets =
    KEYWORDS.consumable, KEYWORDS.weapon, KEYWORDS.key, KEYWORDS.container, KEYWORDS.set

local QUALITY = { poor = 0, common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5 }

local function compare(op, a, b)
    if op == ">" then return a > b elseif op == ">=" then return a >= b
    elseif op == "<" then return a < b elseif op == "<=" then return a <= b end
    return a == b
end

local function levelTest(op, low, high)
    return function(info)
        local level = bags.ItemLevel(info)
        if not level then return false end
        if high then return level >= low and level <= high end
        return compare(op, level, low)
    end
end

local function keywordTest(word)
    if KEYWORDS[word] then return KEYWORDS[word] end
    local name, plus = word:match("^(%a+)(%+?)$")
    local quality = name and QUALITY[name]
    if quality then
        return function(info)
            local q = SafeNumber(info.quality)
            if not q then return false end
            return plus == "+" and q >= quality or q == quality
        end
    end
    local low, high = word:match("^ilvl(%d+)%-(%d+)$")
    if low then return levelTest(nil, tonumber(low), tonumber(high)) end
    local op, value = word:match("^ilvl([<>]=?)(%d+)$")
    if op then return levelTest(op, tonumber(value)) end
    value = word:match("^ilvl=?(%d+)$")
    if value then return levelTest("=", tonumber(value)) end
end

local queries = {}
-- { tests, words, keywords = true when any word is a keyword }.
function bags.ParseQuery(text)
    text = type(text) == "string" and text or ""
    if queries[text] then return queries[text] end
    local query = { tests = {}, words = {}, keywords = false }
    for word in text:lower():gmatch("%S+") do
        local test = keywordTest(word)
        if test then
            query.tests[#query.tests + 1] = test
            query.keywords = true
        else
            query.words[#query.words + 1] = word
        end
    end
    queries[text] = query
    return query
end

function bags.MatchesQuery(query, info, bag, slot)
    if not info then return false end
    for _, test in ipairs(query.tests) do
        if not test(info, bag, slot) then return false end
    end
    if #query.words > 0 then
        local name = bags.ItemName(info):lower()
        for _, word in ipairs(query.words) do
            if not name:find(word, 1, true) then return false end
        end
    end
    return true
end

-- The search box --------------------------------------------------------------------------------

local function nativeSearch(text)
    local set = C_Container and C_Container.SetItemSearch
    if type(set) ~= "function" then return false end
    return pcall(set, text)
end

function bags:Searching()
    return self.searchText ~= nil and self.searchText ~= ""
end

function bags:SetSearch(text)
    text = type(text) == "string" and text or ""
    self.searchText = text
    local query = bags.ParseQuery(text)
    if text ~= "" and query.keywords then
        self.searchQuery, self.nativeSearch = query, false
        nativeSearch("")
    else
        self.searchQuery = nil
        self.nativeSearch = text ~= "" and nativeSearch(text) or false
        if text == "" then nativeSearch("") end
    end
    self:UpdateSlots()
end

function bags:MatchesSearch(info, bag, slot)
    if not self:Searching() then return true end
    if self.searchQuery then return bags.MatchesQuery(self.searchQuery, info, bag, slot) end
    -- Blizzard's search marks what it filters out.
    if self.nativeSearch then return info.isFiltered ~= true end
    return bags.ItemName(info):lower():find(self.searchText:lower(), 1, true) ~= nil
end

-- Tabs ------------------------------------------------------------------------------------------

bags.BUILTIN_TABS = {
    { key = "all", label = "All", query = "" },
    { key = "gear", label = "Gear", query = "gear" },
    { key = "consumable", label = "Consumables", query = "consumable" },
    { key = "trade", label = "Trade", query = "trade" },
    { key = "quest", label = "Quest", query = "quest" },
    { key = "junk", label = "Junk", query = "junk" },
}

-- Grouped by kind, the headings already do what AuroUI's own tabs do: only
-- All and your saved searches stay, and no tabs at all without one.
function bags:Tabs()
    local list = {}
    local grouped = self.db.compact and self.db.group == "kind"
    for _, tab in ipairs(bags.BUILTIN_TABS) do
        if not grouped or tab.key == "all" and #self.db.customTabs > 0 then list[#list + 1] = tab end
    end
    for i, tab in ipairs(self.db.customTabs) do
        list[#list + 1] = { key = "custom" .. i, label = tab.label, query = tab.query, custom = i }
    end
    return list
end

function bags:FindTab(key)
    for _, tab in ipairs(self:Tabs()) do
        if tab.key == key then return tab end
    end
end

-- Keeps the records the active tab shows: its items only.
function bags:FilterRecords(records)
    local tab = self:FindTab(self.activeTab or "all")
    if not tab or tab.query == "" or not self.db.tabs then return records end
    local query, kept = bags.ParseQuery(tab.query), {}
    for _, record in ipairs(records) do
        if record.info and bags.MatchesQuery(query, record.info, record.bag, record.slot) then
            kept[#kept + 1] = record
        end
    end
    return kept
end

-- Saves a search as a tab; returns its key.
function bags:AddTab(query)
    query = type(query) == "string" and query:match("^%s*(.-)%s*$") or ""
    if query == "" then return nil end
    local custom = self.db.customTabs
    for i, tab in ipairs(custom) do
        if tab.query == query then return "custom" .. i end
    end
    custom[#custom + 1] = { label = query, query = query }
    return "custom" .. #custom
end

-- Saved tabs are keyed by place: the active one keeps its tab when an
-- earlier one goes.
function bags:RemoveTab(index)
    if not self.db.customTabs[index] then return false end
    table.remove(self.db.customTabs, index)
    local active = tonumber(tostring(self.activeTab):match("^custom(%d+)$"))
    if active == index then
        self.activeTab = "all"
    elseif active and active > index then
        self.activeTab = "custom" .. (active - 1)
    end
    if not self:FindTab(self.activeTab) then self.activeTab = "all" end
    return true
end

function bags:SelectTab(key)
    if self.activeTab == key then return end
    self.activeTab = key
    self:Rebuild()
end

-- The tab bar: a wrapping row of flat text tabs under the header. The active
-- tab is in the accent and underlined; "+" keeps the search as a tab;
-- right-click a saved tab to remove it.
local TAB_HEIGHT, TAB_PAD, TAB_GAP = 16, 6, 2
local tabParts = setmetatable({}, { __mode = "k" })

local function paintTab(button)
    local part = tabParts[button]
    local active = part.key ~= nil and bags.activeTab == part.key
    Skin:Text(part.label, active and "accent" or (part.hovered and "text" or "muted"))
    part.line:SetShown(active)
end

local function tabClick(button, mouse)
    local part = tabParts[button]
    if part.add then
        local key = bags:AddTab(bags.window.search:GetText())
        if not key then return bags.Say("type a search first, then click + to keep it as a tab.") end
        bags.window.search:SetText("")
        bags.activeTab = key
        bags:Rebuild()
    elseif mouse == "RightButton" and part.custom then
        local label = part.label:GetText()
        bags:RemoveTab(part.custom)
        bags.Say("removed the " .. tostring(label) .. " tab.")
        bags:Rebuild()
    else
        bags:SelectTab(part.key)
    end
end

local function tabEnter(button)
    local part = tabParts[button]
    part.hovered = true
    paintTab(button)
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    if part.add then
        GameTooltip:SetText("New tab", 1, 1, 1)
        GameTooltip:AddLine("Keeps the current search as a tab. Searches can use keywords such as gear, "
            .. "consumable, trade, quest, finished, junk, boe, rare+ or ilvl>50.", 0.8, 0.8, 0.8, true)
    else
        GameTooltip:SetText(part.label:GetText(), 1, 1, 1)
        if part.query ~= "" then GameTooltip:AddLine("Shows only: " .. part.query, 0.8, 0.8, 0.8, true) end
        if part.custom then GameTooltip:AddLine("Right-click to remove this tab.", 0.6, 0.6, 0.6, true) end
    end
    GameTooltip:Show()
end

local function tabLeave(button)
    tabParts[button].hovered = nil
    paintTab(button)
    GameTooltip:Hide()
end

local function tabButton(bar, i)
    local button = bar.buttons[i]
    if button then return button end
    button = CreateFrame("Button", nil, bar)
    local part = { label = UI.Text(button, "", "body") }
    part.label:SetPoint("CENTER")
    part.line = button:CreateTexture(nil, "OVERLAY")
    part.line:SetHeight(Pixel:Px(1, button))
    part.line:SetPoint("BOTTOMLEFT", Pixel:Px(2), 0)
    part.line:SetPoint("BOTTOMRIGHT", -Pixel:Px(2), 0)
    Skin:Texture(part.line, "accent")
    tabParts[button] = part
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", tabClick)
    button:SetScript("OnEnter", tabEnter)
    button:SetScript("OnLeave", tabLeave)
    bar.buttons[i] = button
    return button
end

-- Lays the tabs out in rows no wider than width; returns the bar's height
-- (0 with tabs off).
function bags:LayoutTabBar(bar, width)
    if not self.db.tabs or #self:Tabs() == 0 then
        self.activeTab = "all"
        bar:Hide()
        return 0
    end
    local tabs = self:Tabs()
    if not self:FindTab(self.activeTab) then self.activeTab = "all" end
    local h, pad, gap = Pixel:Px(TAB_HEIGHT), Pixel:Px(TAB_PAD), Pixel:Px(TAB_GAP)
    local x, y = 0, 0
    for i = 1, #tabs + 1 do
        local button = tabButton(bar, i)
        local tab, part = tabs[i], tabParts[button]
        part.add, part.key, part.custom, part.query = tab == nil, tab and tab.key, tab and tab.custom,
            tab and tab.query or ""
        part.label:SetText(tab and tab.label or "+")
        local w = math.ceil(measure(part.label:GetStringWidth())) + pad * 2
        if x > 0 and x + w > width then x, y = 0, y + h + gap end
        button:SetSize(w, h)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -y)
        button:Show()
        paintTab(button)
        x = x + w + gap
    end
    for i = #tabs + 2, #bar.buttons do bar.buttons[i]:Hide() end
    bar:SetSize(width, y + h)
    bar:Show()
    return y + h + gap * 2
end

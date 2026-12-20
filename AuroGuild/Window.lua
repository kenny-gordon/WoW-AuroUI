-- AuroGuild's dashboard (GLD-02, GLD-03): Overview (cards, cash-flow chart,
-- rankings), Members, Ledger, Items and Contents (GLD-06, Contents.lua), with
-- the period, source, gold or
-- items, search and member filters; the footer has the scan status, Refresh,
-- Sync now, Auto sync, Export and the budget. A Guild ledger button sits under
-- Blizzard's guild bank (AuroGuild's own button, anchored there).
local addonName, guild = ...
local engine = AuroEngine
local UI, Skin, List = engine.UI, engine.Skin, engine.List
local Data = guild.Data
local DAY = Data.DAY

local WIDTH, HEIGHT, MIN_W, MIN_H = 860, 560, 700, 440
local PAD, TITLE_H, ROW_H, CARD_H, FOOTER_H = 12, 44, 26, 52, 34
local window, list, cards, chart, scope, footer
local formatDate = date

guild.TABS = {
    { id = "overview", label = "Overview" }, { id = "members", label = "Members" },
    { id = "ledger", label = "Ledger" }, { id = "items", label = "Items" },
    { id = "contents", label = "Contents" },
}
guild.PERIODS = { { value = 7, label = "7 days" }, { value = 30, label = "30 days" }, { value = 0, label = "Everything" } }
guild.SOURCES = { { value = "all", label = "Local + shared" }, { value = "local", label = "Local only" } }
guild.METRICS = { { value = "gold", label = "Gold" }, { value = "items", label = "Items" }, { value = "all", label = "Both" } }
local ACTIONS = { deposit = "Deposit", withdraw = "Withdraw", repair = "Repair", withdrawForTab = "Tab purchase",
    buyTab = "Tab bought", depositSummary = "Challenges", buyRename = "Rename", refundRename = "Rename refund" }

local function view()
    local store = guild.store
    store.view = type(store.view) == "table" and store.view or {}
    local saved = store.view
    if saved.period ~= 7 and saved.period ~= 30 and saved.period ~= 0 then saved.period = 7 end
    if saved.source ~= "all" and saved.source ~= "local" then saved.source = "all" end
    if saved.metric ~= "gold" and saved.metric ~= "items" and saved.metric ~= "all" then saved.metric = "gold" end
    if saved.order ~= "newest" and saved.order ~= "oldest" then saved.order = "newest" end
    saved.tab = saved.tab or "overview"
    return saved
end

local function money(copper) return Data.Money(copper or 0) end
local function stampText(stamp) return formatDate("%Y-%m-%d %H:%M", math.floor(stamp)) end
local function itemName(entry)
    if not entry.item then return "" end
    return entry.item:match("%[(.-)%]") or entry.item
end
local function itemID(entry) return entry.item and tonumber(entry.item:match("item:(%d+)")) end

-- The current numbers, for the window and for tests.
function guild:Snapshot()
    local record = self:Record()
    if not record then return nil end
    local saved = view()
    local days = saved.period > 0 and saved.period or nil
    return record, Data.Summary(record, days, saved.metric, time(), saved.source == "local", self.member), days
end

-- Rows for the list on each tab, filtered by the search. Plain tables, so
-- tests read them without a window.
function guild:Rows(tab)
    local record, summary = self:Snapshot()
    if not record then return {} end
    local search = self.search
    local function matches(...)
        if not search then return true end
        for i = 1, select("#", ...) do
            local value = select(i, ...)
            if type(value) == "string" and value:lower():find(search, 1, true) then return true end
        end
        return false
    end
    local rows = {}
    tab = tab or view().tab
    if tab == "overview" then
        local metric = view().metric == "items" and "items" or "gold"
        local players = {}
        for _, member in pairs(summary.members) do
            local value = metric == "gold" and member.goldIn or member.itemIn
            if value > 0 and matches(member.name) then players[#players + 1] = { name = member.name, value = value } end
        end
        table.sort(players, function(a, b) if a.value ~= b.value then return a.value > b.value end return a.name < b.name end)
        local top = players[1] and players[1].value or 1
        for i, player in ipairs(players) do
            rows[#rows + 1] = { key = player.name, member = player.name,
                cells = { i .. ". " .. player.name, metric == "gold" and money(player.value) or tostring(player.value) },
                bar = { column = 2, value = player.value / top } }
        end
    elseif tab == "members" then
        local names = {}
        for name in pairs(summary.members) do names[name] = true end
        local count = GetGuildRosterInfo and engine.SafeNumber(GetNumGuildMembers and GetNumGuildMembers(), 0) or 0
        for i = 1, count do
            local name = engine.SafeString((GetGuildRosterInfo(i)))
            if name then names[name] = names[name] or "roster" end
        end
        local sorted = {}
        for name in pairs(names) do if matches(name) then sorted[#sorted + 1] = name end end
        table.sort(sorted)
        for _, name in ipairs(sorted) do
            local m = summary.members[name]
            rows[#rows + 1] = { key = name, member = name, selected = self.member == name,
                cells = m and { name, money(m.goldIn), money(m.goldOut), tostring(m.itemIn), tostring(m.itemOut),
                    money(m.repairs) } or { name, "No recorded activity", "", "", "", "" },
                roles = not m and { "text", "muted" } or nil }
        end
    elseif tab == "ledger" then
        local entries = summary.entries
        local ordered = {}
        for _, entry in ipairs(entries) do
            local action = ACTIONS[entry.kind] or entry.kind
            if matches(entry.player, action, itemName(entry)) then ordered[#ordered + 1] = entry end
        end
        if view().order == "oldest" then
            local reversed = {}
            for i = #ordered, 1, -1 do reversed[#reversed + 1] = ordered[i] end
            ordered = reversed
        end
        for _, entry in ipairs(ordered) do
            local flow = Data.Flow(entry)
            local amount = entry.money and money(entry.amount) or (entry.amount .. "x")
            rows[#rows + 1] = { key = entry, entry = entry, member = entry.player,
                cells = { stampText(entry.stamp), entry.player, ACTIONS[entry.kind] or entry.kind,
                    entry.money and "Gold" or itemName(entry), flow == "in" and amount or "",
                    flow == "out" and amount or "", entry.localSeen == false and "Shared" or "Local" },
                roles = { "muted", "text", "text", "text", "accent", "warning", "muted" } }
        end
    elseif tab == "contents" then
        return self:ContentRows(record, matches)
    elseif tab == "items" then
        local items = {}
        for _, item in pairs(summary.items) do
            local name = itemName(item)
            if matches(name) then items[#items + 1] = { item = item, name = name } end
        end
        table.sort(items, function(a, b) return a.name < b.name end)
        for _, entry in ipairs(items) do
            local item = entry.item
            rows[#rows + 1] = { key = item.id, entry = item,
                cells = { entry.name, tostring(item.deposits), tostring(item.withdrawals),
                    tostring(item.deposits - item.withdrawals) } }
        end
    end
    return rows
end

-- The summary cards: label and value for each, for the window and tests.
function guild:Cards()
    local record, summary = self:Snapshot()
    if not record then return {} end
    local known = Data.HasMoneyScan(record)
    local shared = summary.sharedMoney and " (shared)" or ""
    local function amount(value) return known and (money(value) .. shared) or "Not scanned" end
    local budget = Data.BudgetState(record, time())
    local budgetText = "Off"
    if budget then
        budgetText = not budget.known and "Waiting for a gold-log scan"
            or (budget.left >= 0 and (money(budget.left) .. " left") or (money(-budget.left) .. " over"))
    end
    return {
        { label = "Bank balance", value = record.balance and money(record.balance) or "Not seen" },
        { label = "Gold in", value = amount(summary.deposits) },
        { label = "Gold out", value = amount(summary.withdrawals),
          hint = known and summary.repairs > 0 and ("Repairs " .. money(summary.repairs)) or nil },
        { label = "Net", value = amount(summary.deposits - summary.withdrawals) },
        { label = "7-day budget", value = budgetText },
    }
end

local COLUMNS = {
    overview = { { label = "Top contributors" }, { label = "Amount", width = 160, align = "RIGHT" } },
    members = { { label = "Member" }, { label = "Gold in", width = 110, align = "RIGHT" },
        { label = "Gold out", width = 110, align = "RIGHT" }, { label = "Items in", width = 60, align = "RIGHT" },
        { label = "Items out", width = 64, align = "RIGHT" }, { label = "Repairs", width = 100, align = "RIGHT" } },
    ledger = { { label = "Date", width = 110 }, { label = "Member", width = 120 }, { label = "Action", width = 90 },
        { label = "Asset" }, { label = "In", width = 100, align = "RIGHT" }, { label = "Out", width = 100, align = "RIGHT" },
        { label = "Source", width = 50 } },
    items = { { label = "Item" }, { label = "Deposited", width = 80, align = "RIGHT" },
        { label = "Withdrawn", width = 80, align = "RIGHT" }, { label = "Net", width = 70, align = "RIGHT" } },
    contents = { { label = "Item" }, { label = "Count", width = 70, align = "RIGHT" }, { label = "Tabs", width = 260 } },
}
guild.COLUMNS = COLUMNS

-- Window --------------------------------------------------------------------------------------

-- Where a bank item sits, tab by tab, under its tooltip.
local function contentsNote(tooltip, row)
    tooltip:AddLine(" ")
    for _, where in ipairs(row.tabs) do
        tooltip:AddDoubleLine(where.name, tostring(where.count), 0.8, 0.8, 0.8, 1, 1, 1)
    end
end

local function rowTooltip(tooltip, item)
    local entry = item.entry
    if not entry then
        tooltip:SetText(item.member or "")
        tooltip:AddLine("Click to show only this member. Click again to show everyone.", 0.8, 0.8, 0.8, true)
        return
    end
    if entry.stamp then
        tooltip:SetText(ACTIONS[entry.kind] or entry.kind)
        tooltip:AddDoubleLine("Member", entry.player, 0.8, 0.8, 0.8, 1, 1, 1)
        tooltip:AddDoubleLine("Between", stampText(entry.earliest) .. " and " .. stampText(entry.latest),
            0.8, 0.8, 0.8, 1, 1, 1)
        tooltip:AddDoubleLine("Seen", entry.localSeen == false and ("Shared by " .. tostring(entry.origin)) or "Here",
            0.8, 0.8, 0.8, 1, 1, 1)
        if entry.reports and #entry.reports > 0 then
            tooltip:AddLine("Also reported by " .. table.concat(entry.reports, ", "), 0.8, 0.8, 0.8, true)
        end
    elseif itemID(entry) and tooltip.SetItemByID then
        tooltip:SetItemByID(itemID(entry))
        if item.contents then contentsNote(tooltip, item.contents) end
    end
end

function guild.CurrentTab() return view().tab end


local function selectMember(name)
    guild.member = guild.member ~= name and name or nil
    guild:Refresh()
end

local function drawChart()
    local record, summary, days = guild:Snapshot()
    for _, bar in ipairs(chart.bars) do bar:Hide() end
    if not record then return end
    local timeline = Data.Timeline(summary, days, time())
    chart.timeline = timeline
    local width = engine.SafeNumber(chart:GetWidth(), 0) - 16
    local height = engine.SafeNumber(chart:GetHeight(), 0) - 30
    local slot = #timeline > 0 and width / #timeline or 0
    local function bar(index)
        local texture = chart.bars[index]
        if not texture then
            texture = chart:CreateTexture(nil, "ARTWORK")
            chart.bars[index] = texture
        end
        return texture
    end
    for i, bucket in ipairs(timeline) do
        for side, field in ipairs({ "deposits", "withdrawals" }) do
            local texture = bar((i - 1) * 2 + side)
            local value = timeline.maximum > 0 and bucket[field] / timeline.maximum or 0
            texture:ClearAllPoints()
            texture:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", 8 + (i - 1) * slot + (side - 1) * slot * 0.4 + slot * 0.1, 8)
            texture:SetSize(math.max(1, slot * 0.35), math.max(1, height * value))
            Skin:Texture(texture, side == 1 and "accent" or "warning")
            texture:SetShown(bucket[field] > 0)
        end
    end
    chart.note:SetText(#summary.allEntries == 0 and "No gold movement recorded in this period."
        or ("Deposits left, gold out right; " .. timeline.step .. (timeline.step == 1 and " day" or " days")
            .. " per bar."))
end

function guild:Refresh()
    if not window or not window:IsShown() then return end
    local record = self:Record()
    local saved = view()
    window.subtitle:SetText(record and record.name or "Not in a guild")
    for _, tab in ipairs(window.tabs) do tab:Refresh() end
    for _, control in ipairs(window.cycles) do control:Refresh() end
    for i, card in ipairs(self:Cards()) do
        local frame = cards[i]
        frame.label:SetText(card.label)
        frame.value:SetText(card.value)
        frame.hint:SetText(card.hint or "")
    end
    scope:SetText(self.member and ("Showing " .. self.member .. " only  ·  click to show everyone") or "")
    scope:SetShown(self.member ~= nil)
    local overview = saved.tab == "overview"
    chart:SetShown(overview)
    local chartWidth = math.floor(engine.SafeNumber(window.body:GetWidth(), 0) * 0.55)
    chart:SetWidth(math.max(1, chartWidth))
    list.frame:ClearAllPoints()
    list.frame:SetPoint("TOPLEFT", window.body, "TOPLEFT", overview and (chartWidth + 8) or 0, 0)
    list.frame:SetPoint("BOTTOMRIGHT", window.body, "BOTTOMRIGHT")
    if overview then drawChart() end
    list:SetColumns(COLUMNS[saved.tab])
    local rows = self:Rows(saved.tab)
    for _, row in ipairs(rows) do
        row.tooltip = rowTooltip
        if row.member then row.onClick = function() selectMember(row.member) end end
    end
    local empty = saved.tab == "contents"
        and "No tabs recorded yet. Open the guild bank and click each tab once to record what it holds."
        or "Nothing recorded for this view yet. Open the guild bank to scan its logs."
    list:SetEmptyText(record and empty or "Join a guild to record its bank.")
    list:SetItems(rows)
    local sync = self.sync
    footer.status:SetText((sync and sync.status) or self.status or "")
    footer.auto:SetText("Auto sync: " .. (record and record.autoSync and "on" or "off"))
    footer.refresh:SetEnabled(self:IsBankOpen())
    if record and not footer.budget:HasFocus() then
        footer.budget:SetText(record.budget and record.budget > 0 and tostring(record.budget / 10000) or "")
    end
end

local function build()
    if window then return end
    window = CreateFrame("Frame", "AuroGuildFrame", UIParent)
    guild.frame = window
    engine.Appearance:SetOwner(window, addonName)
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetResizable(true)
    if window.SetResizeBounds then window:SetResizeBounds(MIN_W, MIN_H) end
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    Skin:Flat(window, "window", "border")
    Skin:Shadow(window)
    window:Hide()
    engine.Pixel:RegisterWindow(window)
    local special = rawget(_G, "UISpecialFrames")
    if type(special) == "table" then special[#special + 1] = "AuroGuildFrame" end
    UI.RememberPosition(window, view())
    window:SetScript("OnShow", function() guild:Refresh() end)

    local title = UI.Text(window, "Guild bank", "title", "accent")
    title:SetPoint("TOPLEFT", PAD + 2, -13)
    window.subtitle = UI.Text(window, "", "body", "muted")
    window.subtitle:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 1)
    local close = UI.CloseButton(window, 24)
    close:SetPoint("TOPRIGHT", -8, -8)
    window.grip = UI.ResizeGrip(window, function()
        local saved = view()
        saved.w, saved.h = math.floor(window:GetWidth() + 0.5), math.floor(window:GetHeight() + 0.5)
        guild:Refresh()
    end)
    local saved = view()
    if engine.SafeNumber(saved.w) and engine.SafeNumber(saved.h) then
        window:SetSize(math.max(MIN_W, saved.w), math.max(MIN_H, saved.h))
    end

    -- Tabs and the toolbar.
    window.tabs = {}
    local x = PAD
    for _, spec in ipairs(guild.TABS) do
        local tab = UI.Button(window, spec.label, 86, 24, function()
            view().tab = spec.id
            guild:Refresh()
        end)
        tab:SetPoint("TOPLEFT", x, -TITLE_H)
        x = x + 90
        function tab.Refresh()
            local active = view().tab == spec.id
            Skin:Text(tab.label, active and "accent" or "text")
            Skin:Flat(tab, active and "hover" or "control", active and "accent" or "border")
        end
        window.tabs[#window.tabs + 1] = tab
    end
    window.cycles = {}
    local function cycle(choices, key, width)
        local control = UI.Cycle(window, width, 24, choices, function() return view()[key] end, function(value)
            view()[key] = value
            guild:Refresh()
        end)
        window.cycles[#window.cycles + 1] = control
        return control
    end
    local search = UI.SearchBox(window, 160, 24, "Search")
    search:SetPoint("TOPRIGHT", -PAD, -TITLE_H)
    search:HookScript("OnTextChanged", function(self)
        local text = self:GetText()
        guild.search = text ~= "" and text:lower() or nil
        guild:Refresh()
    end)
    -- The filters, on a row of their own under the tabs.
    local period = cycle(guild.PERIODS, "period", 110)
    period:SetPoint("TOPLEFT", PAD, -(TITLE_H + 30))
    local source = cycle(guild.SOURCES, "source", 140)
    source:SetPoint("LEFT", period, "RIGHT", 6, 0)
    local metric = cycle(guild.METRICS, "metric", 100)
    metric:SetPoint("LEFT", source, "RIGHT", 6, 0)
    local order = cycle({ { value = "newest", label = "Newest first" }, { value = "oldest", label = "Oldest first" } },
        "order", 120)
    order:SetPoint("LEFT", metric, "RIGHT", 6, 0)

    -- Cards.
    cards = {}
    local cardTop = TITLE_H + 60
    for i = 1, 5 do
        local card = CreateFrame("Frame", nil, window)
        Skin:Flat(card, "panel", "border")
        card:SetHeight(CARD_H)
        card.label = UI.Text(card, "", "small", "muted")
        card.label:SetPoint("TOPLEFT", 8, -6)
        card.value = UI.Text(card, "", "body")
        card.value:SetPoint("TOPLEFT", 8, -22)
        card.hint = UI.Text(card, "", "small", "muted")
        card.hint:SetPoint("TOPLEFT", 8, -38)
        cards[i] = card
    end
    local function layoutCards()
        local width = (engine.SafeNumber(window:GetWidth(), WIDTH) - PAD * 2 - 4 * 8) / 5
        for i, card in ipairs(cards) do
            card:SetWidth(math.max(80, width))
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", window, "TOPLEFT", PAD + (i - 1) * (width + 8), -cardTop)
        end
    end
    layoutCards()
    window:HookScript("OnSizeChanged", function() layoutCards(); guild:Refresh() end)

    scope = UI.Button(window, "", 300, 20, function() selectMember(guild.member) end)
    scope:SetPoint("TOPLEFT", PAD, -(cardTop + CARD_H + 6))
    scope:Hide()

    -- The body: the chart (Overview) and the list.
    local body = CreateFrame("Frame", nil, window)
    body:SetPoint("TOPLEFT", PAD, -(cardTop + CARD_H + 30))
    body:SetPoint("BOTTOMRIGHT", -PAD, FOOTER_H + PAD)
    window.body = body
    chart = CreateFrame("Frame", nil, body)
    chart:SetPoint("TOPLEFT", body, "TOPLEFT")
    chart:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT")
    chart:SetWidth(300)
    Skin:Flat(chart, "panel", "border")
    chart.bars = {}
    chart.note = UI.Text(chart, "", "small", "muted")
    chart.note:SetPoint("TOPLEFT", 8, -6)
    chart.note:SetPoint("TOPRIGHT", -8, -6)
    chart:EnableMouse(true)
    chart:SetScript("OnEnter", function(self)
        local timeline = self.timeline
        if not timeline then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Gold in and out")
        for _, bucket in ipairs(timeline) do
            GameTooltip:AddDoubleLine(formatDate("%m-%d", math.floor(bucket.start)),
                money(bucket.deposits) .. " in / " .. money(bucket.withdrawals) .. " out", 0.8, 0.8, 0.8, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    chart:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local listPanel = CreateFrame("Frame", nil, body)
    listPanel:SetAllPoints(body)
    list = List.Create(listPanel, { rowHeight = ROW_H, header = true, empty = "Nothing recorded yet." })
    guild.list = list

    -- The footer.
    footer = CreateFrame("Frame", nil, window)
    footer:SetPoint("BOTTOMLEFT", PAD, PAD)
    footer:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    footer:SetHeight(FOOTER_H - 6)
    footer.refresh = UI.Button(footer, "Refresh", 80, 24, function() guild:Scan() end)
    footer.refresh:SetPoint("LEFT")
    UI.Tooltip(footer.refresh, "Refresh", "Read the guild bank's logs again. The bank must be open.")
    footer.sync = UI.Button(footer, "Sync now", 86, 24, function() if guild.sync then guild.sync:Hello(true) end end)
    footer.sync:SetPoint("LEFT", footer.refresh, "RIGHT", 6, 0)
    UI.Tooltip(footer.sync, "Sync now", "Compare records with guild members who share, for the next hour.")
    footer.auto = UI.Button(footer, "Auto sync: off", 110, 24, function()
        local record = guild:Record()
        if record and guild.sync then guild.sync:SetAuto(not record.autoSync) end
        guild:Refresh()
    end)
    footer.auto:SetPoint("LEFT", footer.sync, "RIGHT", 6, 0)
    UI.Tooltip(footer.auto, "Auto sync", "Share this guild's records with members who share too, whenever you "
        .. "log in or scan. Others can then see bank tabs you can see and they cannot.")
    footer.budget = UI.EditBox(footer, 90, 24, "Budget (g)")
    footer.budget:SetPoint("RIGHT")
    footer.budget:SetScript("OnEnterPressed", function(self)
        guild:SetBudget(self:GetText())
        self:ClearFocus()
    end)
    UI.Tooltip(footer.budget, "Seven-day budget", "Gold out allowed over seven days, as a reminder only; "
        .. "it never blocks a withdrawal. 0 turns it off.")
    footer.export = UI.Button(footer, "Export", 70, 24, function() guild:Export() end)
    footer.export:SetPoint("LEFT", footer.auto, "RIGHT", 6, 0)
    UI.Tooltip(footer.export, "Export", "This view as comma-separated text to copy into a spreadsheet "
        .. "(/auro guild export).")
    footer.status = UI.Text(footer, "", "small", "muted")
    footer.status:SetPoint("LEFT", footer.export, "RIGHT", 10, 0)
    footer.status:SetPoint("RIGHT", footer.budget, "LEFT", -10, 0)
    footer.status:SetJustifyH("LEFT")
end

function guild:SetBudget(text)
    local record = self:Record()
    if not record then self.handle:Say("join a guild before setting a budget.") return false end
    local copper, problem = Data.ParseBudget(text)
    if not copper then self.handle:Say(problem) return false end
    record.budget = copper
    self:Refresh()
    return true
end

function guild:Show()
    build()
    window:Show()
    self:Refresh()
end

function guild:Toggle()
    if window and window:IsShown() then window:Hide() else self:Show() end
end

function guild:HideWindow()
    if window then window:Hide() end
end

function guild:WindowShown() return window ~= nil and window:IsShown() == true end

-- The button under Blizzard's guild bank ----------------------------------------------------------

function guild:EnsureButton()
    local bank = rawget(_G, "GuildBankFrame")
    if not self.button and bank then
        local button = UI.Button(UIParent, "Guild ledger", 110, 22, function() guild:Toggle() end)
        button:SetPoint("TOPRIGHT", bank, "BOTTOMRIGHT", 0, -2)
        button:SetFrameStrata("HIGH")
        UI.Tooltip(button, "Guild ledger", "AuroGuild's record of this bank's gold and items.")
        self.button = button
    end
    if self.button then
        self.button:SetShown(self.active == true and self.db.bankButton and bank ~= nil and bank:IsShown() == true)
    end
end

function guild:ButtonShown() return self.button ~= nil and self.button:IsShown() == true end

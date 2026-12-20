-- AuroGuild's bank contents (GLD-06), export (GLD-07) and large-withdrawal
-- warnings (GLD-08).
--
-- Contents: the game only sends a tab's items while that tab is shown, so
-- each tab is recorded as you look at it (GUILDBANKBAGSLOTS_CHANGED), with the
-- time it was seen. Nothing is asked of the server, so Blizzard's bank and
-- other addons see no extra traffic. A slot that reads as restricted leaves
-- that tab's last record as it was.
--
-- Export: the current view of the dashboard as comma-separated text, for a
-- spreadsheet. Warnings: after a scan, gold taken out above the chosen amount
-- in the last seven days is said once in chat.
local _, guild = ...
local engine = AuroEngine
local Data = guild.Data
local IsSecret, SafeNumber, SafeString = engine.IsSecret, engine.SafeNumber, engine.SafeString

guild.SLOTS_PER_TAB = 98
local WITHDRAW = { withdraw = true, withdrawal = true }

local function linkID(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end

-- Records the tab the bank shows now. Returns true when it was recorded.
function guild:ReadContents()
    if not self:IsBankOpen() then return false end
    local record = self:Record()
    local current = rawget(_G, "GetCurrentGuildBankTab")
    if not record or type(current) ~= "function" or type(GetGuildBankItemLink) ~= "function" then return false end
    local tab = SafeNumber(current())
    if not tab then return false end
    local name, _, viewable = GetGuildBankTabInfo(tab)
    if IsSecret(viewable) or not viewable then return false end
    local items, used = {}, 0
    for slot = 1, guild.SLOTS_PER_TAB do
        local link = GetGuildBankItemLink(tab, slot)
        if IsSecret(link) then return false end
        local id = linkID(link)
        if id then
            local _, count = GetGuildBankItemInfo(tab, slot)
            if IsSecret(count) then return false end
            local held = items[id]
            if not held then
                held = { link = link, count = 0 }
                items[id] = held
            end
            held.count = held.count + SafeNumber(count, 1)
            used = used + 1
        end
    end
    record.contents = type(record.contents) == "table" and record.contents or {}
    record.contents[tab] = { name = SafeString(name) or ("Tab " .. tab), stamp = time(), items = items, used = used }
    -- Tabs the guild no longer has go.
    local tabs = SafeNumber(GetNumGuildBankTabs())
    if tabs then
        for known in pairs(record.contents) do
            if known > tabs then record.contents[known] = nil end
        end
    end
    self:Refresh()
    return true
end

-- One row per item across the recorded tabs; matches(name, tabName) filters.
function guild:ContentRows(record, matches)
    local byItem = {}
    for tab, seen in pairs(type(record.contents) == "table" and record.contents or {}) do
        for id, held in pairs(seen.items) do
            local name = held.link:match("%[(.-)%]") or ("Item " .. id)
            local row = byItem[id]
            if not row then
                row = { id = id, name = name, link = held.link, count = 0, tabs = {} }
                byItem[id] = row
            end
            row.count = row.count + held.count
            row.tabs[#row.tabs + 1] = { tab = tab, name = seen.name, count = held.count }
        end
    end
    local list = {}
    for _, row in pairs(byItem) do
        table.sort(row.tabs, function(a, b) return a.tab < b.tab end)
        local names = {}
        for _, where in ipairs(row.tabs) do names[#names + 1] = where.name end
        row.where = table.concat(names, ", ")
        if matches(row.name, row.where) then list[#list + 1] = row end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    local rows = {}
    for _, row in ipairs(list) do
        rows[#rows + 1] = { key = "item:" .. row.id, entry = { item = row.link }, contents = row,
            cells = { row.name, tostring(row.count), row.where } }
    end
    return rows
end

-- Which tabs were recorded and when, for the status line and tooltips.
function guild:ContentsSeen(record)
    local seen = {}
    for tab, entry in pairs(type(record.contents) == "table" and record.contents or {}) do
        seen[#seen + 1] = { tab = tab, name = entry.name, stamp = entry.stamp, used = entry.used }
    end
    table.sort(seen, function(a, b) return a.tab < b.tab end)
    return seen
end

-- Keeps only well-formed contents.
function Data.RepairContents(record)
    if record.contents == nil then return end
    if type(record.contents) ~= "table" then record.contents = nil return end
    for tab, seen in pairs(record.contents) do
        local ok = type(tab) == "number" and type(seen) == "table" and type(seen.items) == "table"
            and type(seen.name) == "string" and type(seen.stamp) == "number"
        if ok then
            for id, held in pairs(seen.items) do
                if type(id) ~= "number" or type(held) ~= "table" or type(held.link) ~= "string"
                    or type(held.count) ~= "number" then
                    seen.items[id] = nil
                end
            end
            seen.used = type(seen.used) == "number" and seen.used or 0
        else
            record.contents[tab] = nil
        end
    end
end

-- Export -------------------------------------------------------------------------------------

local function csvField(text)
    text = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    if text:find('[,"\n]') then text = '"' .. text:gsub('"', '""') .. '"' end
    return text
end

-- The tab's rows as comma-separated text, with a header line.
function guild:ExportText(tab)
    local columns = guild.COLUMNS[tab]
    if not columns then return nil end
    local lines, header = {}, {}
    for _, column in ipairs(columns) do header[#header + 1] = csvField(column.label) end
    lines[1] = table.concat(header, ",")
    local rows = self:Rows(tab)
    for _, row in ipairs(rows) do
        local cells = {}
        for i = 1, #columns do cells[i] = csvField(row.cells[i]) end
        lines[#lines + 1] = table.concat(cells, ",")
    end
    return table.concat(lines, "\n"), #rows
end

function guild:Export(tab)
    tab = tab or guild.CurrentTab()
    local text, count = self:ExportText(tab)
    if not text then return false end
    local label = tab
    for _, spec in ipairs(guild.TABS) do if spec.id == tab then label = spec.label end end
    engine.UI.ShowShare("export", { title = "Export: " .. label,
        note = count .. (count == 1 and " row" or " rows") .. " as comma-separated text, with this view's filters. "
            .. "Ctrl+C copies it for a spreadsheet.",
        text = text })
    return true
end

-- Large withdrawals ---------------------------------------------------------------------------

-- Says gold taken out over the warning amount in the last seven days, each
-- withdrawal once. Returns how many were said.
function guild:CheckWithdrawals(now)
    local threshold = self.db and self.db.warnGold or 0
    local record = self:Record()
    if threshold <= 0 or not record then return 0 end
    now = now or time()
    local said = 0
    for _, entry in ipairs(record.entries) do
        if entry.money and WITHDRAW[entry.kind] and not entry.warned and entry.stamp >= now - Data.WEEK
            and entry.amount >= threshold * 10000 then
            entry.warned = true
            said = said + 1
            if said <= 5 then
                self.handle:Say(entry.player .. " took " .. Data.Money(entry.amount) .. " out of the guild bank ("
                    .. date("%Y-%m-%d", math.floor(entry.stamp)) .. ").")
            end
        end
    end
    if said > 5 then self.handle:Say((said - 5) .. " more large withdrawals; see the Ledger.") end
    return said
end

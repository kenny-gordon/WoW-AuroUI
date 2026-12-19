-- AuroGuild's records (GLD-01, GLD-03, GLD-05): reading Blizzard's guild-bank
-- logs, removing overlap with the last read, merging peer records, sums,
-- time buckets and the advisory budget. Ported from EverGuild 0.4.1.
-- Docs/Reviews/M16-AuroGuild.md.
local _, guild = ...
local engine = AuroEngine
local IsSecret = engine.IsSecret

local Data = {}
guild.Data = Data
local DAY = 86400
Data.DAY, Data.WEEK, Data.MAX_ENTRIES = DAY, 7 * DAY, 10000

-- Money-log kinds and their direction; "info" is listed but not counted.
Data.FLOWS = {
    deposit = "in", withdraw = "out", withdrawal = "out", repair = "out",
    withdrawForTab = "out", buyTab = "info", depositSummary = "in",
    buyRename = "out", refundRename = "in",
}
local FLOWS = Data.FLOWS

-- The money log's tab number, after the item tabs.
function Data.MoneyTab()
    return (tonumber(rawget(_G, "MAX_GUILDBANK_TABS")) or 8) + 1
end

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = copy(item) end
    return result
end

-- The current guild's record and key ("Realm:Name"), made on first use.
function Data.Guild(store)
    if type(GetGuildInfo) ~= "function" or type(store) ~= "table" then return nil end
    local name, _, _, realm = GetGuildInfo("player")
    if IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
    if IsSecret(realm) or type(realm) ~= "string" or realm == "" then realm = GetRealmName() end
    local key = tostring(realm) .. ":" .. name
    store.guilds = store.guilds or {}
    local record = store.guilds[key]
    if not record then
        record = { name = name, entries = {}, logs = {}, budget = 0 }
        store.guilds[key] = record
    end
    return record, key
end

local function number(value)
    if IsSecret(value) or type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then return nil end
    return value
end

-- One log's entries, or nil, a reason and whether names are still loading.
function Data.ReadLog(tab, now)
    local money = tab == Data.MoneyTab()
    local count
    if money then count = number(GetNumGuildBankMoneyTransactions())
    else count = number(GetNumGuildBankTransactions(tab)) end
    if not count or count % 1 ~= 0 or count > 10000 then return nil, "The bank log's size could not be read." end
    local entries = {}
    for i = 1, count do
        local kind, player, amount, item, source, target, years, months, days, hours
        if money then
            kind, player, amount, years, months, days, hours = GetGuildBankMoneyTransaction(i)
        else
            kind, player, item, amount, source, target, years, months, days, hours = GetGuildBankTransaction(tab, i)
        end
        if money and not IsSecret(kind) then
            if kind == "depositSummary" and not IsSecret(player) and player == nil then player = "Guild challenges" end
            if kind == "buyTab" and not IsSecret(amount) and amount == nil then amount = 0 end
        end
        if IsSecret(kind) or IsSecret(player) or IsSecret(item)
            or type(kind) ~= "string" or type(player) ~= "string"
            or (not money and type(item) ~= "string") or not number(amount)
            or not number(years) or not number(months) or not number(days) or not number(hours)
            or (not money and ((source ~= nil and not number(source)) or (target ~= nil and not number(target)))) then
            local loading = (not IsSecret(player) and player == nil) or (not money and not IsSecret(item) and item == nil)
            return nil, "Part of the bank log could not be read (tab " .. tab .. ", entry " .. i
                .. "); the earlier records were kept.", loading
        end
        if (money and not FLOWS[kind]) or (not money and kind ~= "deposit" and kind ~= "withdraw" and kind ~= "move") then
            return nil, "The bank log has an entry AuroGuild does not know (" .. kind .. "); the earlier records were kept."
        end
        if kind == "withdrawal" then kind = "withdraw" end
        -- Blizzard gives the time since, in calendar parts, not a timestamp.
        local age = (((years * 365 + months * 30 + days) * 24) + hours) * 3600
        local itemID = item and item:match("item:(%d+)") or ""
        entries[#entries + 1] = {
            kind = kind, player = player, amount = amount, item = item, tab = tab,
            money = money, stamp = now - age, observed = now,
            earliest = now - (((years * 366 + months * 31 + days) * 24 + hours + 1) * 3600),
            latest = now - (((years * 365 + months * 28 + days) * 24 + hours) * 3600),
            signature = table.concat({ kind, player, tostring(amount), itemID,
                tostring(source or ""), tostring(target or "") }, "\031"),
        }
    end
    return entries
end

local function same(a, b)
    return a.signature == b.signature and a.earliest <= b.latest + 120 and b.earliest <= a.latest + 120
end

-- Whether gold totals are known: a money log was read here or shared.
function Data.HasMoneyScan(record)
    if not record then return false end
    if record.moneyScanned or record.peerMoneyKnown then return true end
    local log = record.logs[Data.MoneyTab()]
    if log and #log > 0 then record.moneyScanned = true; return true end
    for _, entry in ipairs(record.entries) do
        if entry.money and entry.localSeen ~= false then record.moneyScanned = true; return true end
    end
    return false
end

local function entryKey(entry)
    return table.concat({ entry.kind, entry.player, tostring(entry.amount),
        entry.item and (entry.item:match("item:(%d+)") or entry.item) or "",
        tostring(entry.tab), entry.money and "gold" or "items" }, "\031")
end

function Data.Trim(record)
    if #record.entries <= Data.MAX_ENTRIES then return end
    table.sort(record.entries, function(a, b)
        if a.stamp ~= b.stamp then return a.stamp < b.stamp end
        return a.observed < b.observed
    end)
    local kept = {}
    for i = #record.entries - Data.MAX_ENTRIES + 1, #record.entries do kept[#kept + 1] = record.entries[i] end
    record.entries, record.trimmed = kept, true
end

-- Adds entries read here (sender nil) or shared by sender, matching ones
-- already known. Returns added, matched; or nil and a reason.
function Data.Merge(record, incoming, sender)
    local buckets, used = {}, {}
    for _, entry in ipairs(record.entries) do
        if sender or entry.localSeen == false then
            local key = entryKey(entry)
            buckets[key] = buckets[key] or { entries = {}, first = 1 }
            local bucket = buckets[key].entries
            bucket[#bucket + 1] = entry
        end
    end
    local added, matched, comparisons, ambiguous, changes = 0, 0, 0, false, {}
    for _, entry in ipairs(incoming) do
        if entry.kind ~= "move" then
            local bucket = buckets[entryKey(entry)]
            local candidates = bucket and bucket.entries or {}
            local match
            for i = bucket and bucket.first or 1, #candidates do
                local candidate = candidates[i]
                comparisons = comparisons + 1
                if comparisons > 200000 then return nil, "Too many shared records matched more than one; nothing was changed." end
                if not used[candidate] and candidate.earliest <= entry.latest + 120
                    and entry.earliest <= candidate.latest + 120 then
                    if match then ambiguous = true; break end
                    match = candidate
                end
            end
            if match then
                used[match] = true
                while candidates[bucket.first] and used[candidates[bucket.first]] do bucket.first = bucket.first + 1 end
                matched = matched + 1
            else
                added = added + 1
            end
            changes[#changes + 1] = { target = match, entry = entry }
        end
    end
    for _, change in ipairs(changes) do
        local match, entry = change.target, change.entry
        if not match then
            match = copy(entry)
            match.localSeen = not sender
            record.entries[#record.entries + 1] = match
        elseif not sender then
            local origin, reports = match.origin, match.reports
            for key, value in pairs(entry) do match[key] = value end
            match.origin, match.reports, match.localSeen = origin, reports, true
        end
        if sender then
            match.origin = match.origin or entry.origin or sender
            match.reports = match.reports or {}
            if #match.reports < 8 then
                local known = false
                for _, reporter in ipairs(match.reports) do if reporter == sender then known = true; break end end
                if not known then match.reports[#match.reports + 1] = sender end
            end
        end
    end
    record.syncAmbiguous = record.syncAmbiguous or ambiguous
    Data.Trim(record)
    return added, matched
end

-- A fresh read of one tab: skips what overlaps the previous read.
function Data.Import(record, tab, incoming, now)
    local previous = record.logs[tab]
    local overlap = 0
    if previous then
        for size = math.min(#previous, #incoming), 1, -1 do
            local matches = true
            for i = 1, size do
                if not same(previous[#previous - size + i], incoming[i]) then matches = false; break end
            end
            if matches then overlap = size; break end
        end
        if #previous > 0 and #incoming > 0 and overlap == 0 then record.gap = true end
    end
    local fresh = {}
    for i = overlap + 1, #incoming do fresh[#fresh + 1] = incoming[i] end
    local added, problem = Data.Merge(record, fresh)
    if not added then return nil, problem end
    -- An empty reply can mean lost permissions: keep the last read to compare with.
    if #incoming > 0 then record.logs[tab] = incoming end
    record.lastScan = now
    if tab == Data.MoneyTab() then record.moneyScanned = true end
    return true
end

-- Totals over days (nil: everything) for metric "gold", "items" or "all".
function Data.Summary(record, days, metric, now, localOnly, member)
    local result = { deposits = 0, withdrawals = 0, repairs = 0, players = {}, entries = {},
        allEntries = {}, members = {}, items = {}, localCount = 0, sharedCount = 0 }
    local cutoff = days and now - days * DAY or -math.huge
    for _, entry in ipairs(record.entries) do
        if entry.stamp >= cutoff and (not localOnly or entry.localSeen ~= false)
            and (not member or entry.player == member) and entry.kind ~= "move" then
            result.allEntries[#result.allEntries + 1] = entry
            local source = entry.localSeen == false and "sharedCount" or "localCount"
            result[source] = result[source] + 1
            local flow = entry.money and FLOWS[entry.kind]
            if entry.money then
                if entry.localSeen == false then result.sharedMoney = true end
                if flow == "in" then result.deposits = result.deposits + entry.amount
                elseif flow == "out" then
                    result.withdrawals = result.withdrawals + entry.amount
                    if entry.kind == "repair" then result.repairs = result.repairs + entry.amount end
                end
            end
            if flow ~= "info" and entry.kind ~= "depositSummary" then
                local player = result.members[entry.player] or { name = entry.player, goldIn = 0, goldOut = 0,
                    itemIn = 0, itemOut = 0, repairs = 0, count = 0 }
                result.members[entry.player] = player
                player.count = player.count + 1
                local incoming = flow == "in" or entry.kind == "deposit"
                local field = entry.money and (incoming and "goldIn" or "goldOut") or (incoming and "itemIn" or "itemOut")
                player[field] = player[field] + entry.amount
                if entry.kind == "repair" then player.repairs = player.repairs + entry.amount end
            end
            if not entry.money and entry.item then
                local id = entry.item:match("item:(%d+)") or entry.item
                local item = result.items[id] or { id = id, item = entry.item, deposits = 0, withdrawals = 0 }
                result.items[id] = item
                if entry.localSeen ~= false then item.item = entry.item end
                local field = entry.kind == "deposit" and "deposits" or "withdrawals"
                item[field] = item[field] + entry.amount
            end
            if metric == "all" or (metric == "gold") == entry.money then
                result.entries[#result.entries + 1] = entry
                if metric ~= "all" and flow ~= "info" and entry.kind ~= "depositSummary" then
                    local player = result.players[entry.player] or { name = entry.player, deposits = 0, withdrawals = 0 }
                    result.players[entry.player] = player
                    local field = (flow == "in" or entry.kind == "deposit") and "deposits" or "withdrawals"
                    player[field] = player[field] + entry.amount
                end
            end
        end
    end
    local function newest(a, b)
        if a.stamp ~= b.stamp then return a.stamp > b.stamp end
        if a.observed ~= b.observed then return a.observed > b.observed end
        return a.player < b.player
    end
    table.sort(result.entries, newest)
    table.sort(result.allEntries, newest)
    return result
end

-- Gold in and out per bucket: up to 14 buckets over the period.
function Data.Timeline(summary, days, now)
    local oldest = summary.allEntries[#summary.allEntries]
    local range = days or (oldest and math.max(1, math.ceil((now - oldest.stamp) / DAY)) or 7)
    local step = math.max(1, math.ceil(range / 14))
    local count = math.ceil(range / step)
    local start = now - count * step * DAY
    local result = { step = step, maximum = 0 }
    for i = 1, count do
        result[i] = { start = start + (i - 1) * step * DAY, finish = math.min(now, start + i * step * DAY),
            deposits = 0, withdrawals = 0, count = 0 }
    end
    for _, entry in ipairs(summary.allEntries) do
        local flow = entry.money and FLOWS[entry.kind]
        if flow == "in" or flow == "out" then
            local index = math.max(1, math.min(count, math.floor((entry.stamp - start) / (step * DAY)) + 1))
            local bucket = result[index]
            local field = flow == "in" and "deposits" or "withdrawals"
            bucket[field] = bucket[field] + entry.amount
            bucket.count = bucket.count + 1
            result.maximum = math.max(result.maximum, bucket.deposits, bucket.withdrawals)
        end
    end
    return result
end

-- "in", "out" or "info".
function Data.Flow(entry)
    if entry.money then return FLOWS[entry.kind] end
    return entry.kind == "deposit" and "in" or "out"
end

-- The budget in copper from typed gold, or nil and a reason.
function Data.ParseBudget(text)
    text = tostring(text or ""):match("^%s*(.-)%s*$")
    local gold = tonumber(text)
    local fraction = text:match("%.(%d*)$")
    if not text:match("^%d+%.?%d*$") or (fraction and #fraction > 4) or not gold or gold > 1000000000 then
        return nil, "Enter a budget from 0 to 1,000,000,000 gold."
    end
    return math.floor(gold * 10000 + 0.5)
end

-- Gold out over the last seven days and what is left of the budget.
function Data.BudgetState(record, now)
    if not record or (record.budget or 0) <= 0 then return nil end
    local spent = Data.Summary(record, 7, "gold", now).withdrawals
    return { budget = record.budget, spent = spent, left = record.budget - spent, known = Data.HasMoneyScan(record) }
end

function Data.Money(copper)
    local sign = copper < 0 and "-" or ""
    copper = math.floor(math.abs(copper))
    return string.format("%s%dg %02ds %02dc", sign, math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

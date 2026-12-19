-- Moving items between the bags and the bank (BAG-10, BAG-11). Only while
-- the bank is open and out of combat, one item per step on a timer like the
-- junk sale; a move counts once the item has left its slot.
--
-- Deposit and Take move the items the bag search or bag tab shows: with no
-- search and the All tab nothing is chosen and nothing moves. They use the
-- same right-click move as Blizzard's bank (UseContainerItem with the bank
-- type), so the bank shown in Blizzard's bank is the one used.
--
-- The restock list (off by default) is saved per character: item ID and
-- count. When the bank opens, AuroBags takes stacks from it until the bags
-- hold the count, splitting the last stack into an empty bag slot.
local _, bags = ...
local engine = AuroEngine
local SafeNumber, IsSecret = engine.SafeNumber, engine.IsSecret

local MOVE_INTERVAL = 0.2
local CONFIRM_TRIES = 5
local RESTOCK_DELAY = 0.5

local function container() return rawget(_G, "C_Container") or {} end
local function bankAPI() return rawget(_G, "C_Bank") or {} end

-- Panels where a right-click would sell, attach or trade the item instead.
local OTHER_PANELS = { "MerchantFrame", "SendMailFrame", "TradeFrame", "AuctionHouseFrame", "AuctionFrame",
    "GuildBankFrame" }

local function shown(frame)
    if type(frame) ~= "table" then return false end
    local check = frame.IsVisible or frame.IsShown
    if type(check) ~= "function" then return false end
    local ok, value = pcall(check, frame)
    return ok and value == true
end

-- Why nothing may move now, or nil.
local function blocked()
    if not bags:BankIsOpen() then return "open the bank to move items." end
    if bags.InCombat() then return "items can be moved after combat." end
    if bags.atMerchant then return "close the merchant to move items." end
    for _, name in ipairs(OTHER_PANELS) do
        if shown(rawget(_G, name)) then return "close the other window to move items." end
    end
end
bags.MoveBlocked = blocked

local function cursorEmpty()
    local get = rawget(_G, "GetCursorInfo")
    if type(get) ~= "function" then return true end
    local ok, kind = pcall(get)
    return ok and kind == nil
end

local function clearCursor()
    local clear = rawget(_G, "ClearCursor")
    if type(clear) == "function" then pcall(clear) end
end

local function freeIn(list)
    local free = 0
    for _, bag in ipairs(list) do free = free + bags.FreeIn(bag) end
    return free
end

local function plural(n, one, many) return n == 1 and one or many end

-- Whether the bank type takes the item; the warband bank refuses unless
-- the client says yes.
local function allowed(bankType, bag, slot)
    local check, location = bankAPI().IsItemAllowedInBankType, rawget(_G, "ItemLocation")
    if type(check) ~= "function" or type(location) ~= "table" or type(location.CreateFromBagAndSlot) ~= "function" then
        return bankType ~= bags.BANK_ACCOUNT
    end
    local ok, place = pcall(location.CreateFromBagAndSlot, location, bag, slot)
    if not ok or not place then return false end
    local ok2, yes = pcall(check, bankType, place)
    return ok2 and yes == true
end

-- Selection --------------------------------------------------------------------------------------

function bags:HasSelection()
    if self:Searching() then return true end
    return self.db.tabs and self.activeTab ~= nil and self.activeTab ~= "all" or false
end

-- The items the search and tab show: "in" from the bags, "out" from the bank.
function bags:ShownItems(direction)
    local bankType = bags.BankType()
    local source = direction == "in" and bags.BAGS or bags.BankContainers(bankType)
    local list = {}
    for _, record in ipairs(self:FilterRecords(bags.Scan(source).records)) do
        local info = record.info
        local itemID = info and SafeNumber(info.itemID)
        if itemID and info.isLocked ~= true and not IsSecret(info.isLocked)
            and self:MatchesSearch(info, record.bag, record.slot)
            and (direction ~= "in" or allowed(bankType, record.bag, record.slot)) then
            list[#list + 1] = { bag = record.bag, slot = record.slot, itemID = itemID,
                count = SafeNumber(info.stackCount, 1) }
        end
    end
    return list
end

-- Moving -----------------------------------------------------------------------------------------

-- Moves not yet seen: the slot emptied, holds another item, or holds fewer.
local function pending(job)
    local waiting = 0
    for _, entry in ipairs(job.attempted) do
        if not entry.done then
            local info, readable = bags.ItemInfo(entry.bag, entry.slot)
            if not readable and info == nil then
                waiting = waiting + 1
            elseif not info or SafeNumber(info.itemID) ~= entry.itemID
                or SafeNumber(info.stackCount, 1) < entry.count then
                entry.done = true
                job.moved = job.moved + 1
            else
                waiting = waiting + 1
            end
        end
    end
    return waiting
end

local function finish()
    local job = bags.moving
    if not job then return end
    local waiting = pending(job)
    if waiting > 0 and job.tries < CONFIRM_TRIES then
        job.tries = job.tries + 1
        bags.handle:After(MOVE_INTERVAL, finish)
        return
    end
    bags.moving = nil
    if job.report then job.report(job, waiting) end
end

-- Runs a move list one entry per step. use(entry) makes the move and returns
-- true when it was made.
local function run(kind, list, use, report)
    bags.moving = { kind = kind, moved = 0, tries = 0, attempted = {}, report = report }
    local index = 0
    local function step()
        local job = bags.moving
        if not job then return end
        index = index + 1
        local entry = list[index]
        if not entry or blocked() then return finish() end
        -- The bags may have changed since the list was made: move only the same item.
        local info = bags.ItemInfo(entry.bag, entry.slot)
        if info and SafeNumber(info.itemID) == entry.itemID and info.isLocked ~= true and not IsSecret(info.isLocked) then
            entry.count = SafeNumber(info.stackCount, 1)
            if use(entry) then job.attempted[#job.attempted + 1] = entry end
        end
        if job.stopped then return finish() end
        bags.handle:After(MOVE_INTERVAL, step)
    end
    step()
end

-- Deposit ("in") or take ("out") every shown item. Returns how many it will try.
function bags:MoveShown(direction)
    if self.moving then return 0 end
    local reason = blocked()
    if reason then
        bags.Say(reason)
        return 0
    end
    if not self:HasSelection() then
        bags.Say("search or pick a tab first; only the items it shows are moved.")
        return 0
    end
    local use = container().UseContainerItem
    if type(use) ~= "function" then return 0 end
    local list = self:ShownItems(direction)
    if #list == 0 then
        bags.Say(direction == "in" and "no shown items to deposit." or "no shown items to take.")
        return 0
    end
    local bankType = bags.BankType()
    local into = direction == "in" and bags.BankContainers(bankType) or bags.BAGS
    run(direction, list, function(entry)
        if freeIn(into) <= 0 then
            bags.moving.stopped = true
            bags.moving.full = true
            return false
        end
        if direction == "in" then return pcall(use, entry.bag, entry.slot, nil, bankType) end
        return pcall(use, entry.bag, entry.slot)
    end, function(job, waiting)
        local n = job.moved
        if direction == "in" then
            bags.Say(string.format("moved %d %s to the bank.", n, plural(n, "item", "items")))
        else
            bags.Say(string.format("took %d %s from the bank.", n, plural(n, "item", "items")))
        end
        if job.full then bags.Say(direction == "in" and "the bank is full." or "your bags are full.") end
        if waiting > 0 then
            bags.Say(string.format("could not confirm %d %s; check your bags and the bank.", waiting,
                plural(waiting, "move", "moves")))
        end
    end)
    return #list
end

-- The module turned off or the bank closed mid-move.
function bags:StopMoves()
    self.moving = nil
end

-- Restock ----------------------------------------------------------------------------------------

local function restockList()
    local store = bags.store
    local char = type(store) == "table" and store.char
    return type(char) == "table" and type(char.restock) == "table" and char.restock or nil
end

function bags:RestockCount()
    local n = 0
    for _ in pairs(restockList() or {}) do n = n + 1 end
    return n
end

-- Sets an item's count; 0 removes it. Returns the count kept.
function bags:SetRestock(itemID, count)
    local list = restockList()
    itemID, count = tonumber(itemID), tonumber(count)
    if not list or not itemID or itemID < 1 or itemID % 1 ~= 0 or not count or count < 0 or count % 1 ~= 0 then
        bags.Say("use /auro bags restock <item ID or link> <count>.")
        return nil
    end
    list[itemID] = count > 0 and count or nil
    if self.bankView and self.bankView:IsShown() then self:RebuildBank() end
    return list[itemID]
end

function bags:ClearRestock()
    local list = restockList()
    if not list then return end
    for itemID in pairs(list) do list[itemID] = nil end
    if self.bankView and self.bankView:IsShown() then self:RebuildBank() end
end

function bags.ItemLabel(itemID)
    local api = rawget(_G, "C_Item") or {}
    local getters = { api.GetItemNameByID, api.GetItemInfo, rawget(_G, "GetItemInfo") }
    for i = 1, 3 do
        local get = getters[i]
        if type(get) == "function" then
            local ok, name = pcall(get, itemID)
            if ok and type(name) == "string" and not IsSecret(name) and name ~= "" then return name end
        end
    end
    return "item " .. itemID
end

-- "<name> x<count>" for each entry, in item ID order.
function bags:RestockLines()
    local ids, lines = {}, {}
    for itemID in pairs(restockList() or {}) do ids[#ids + 1] = itemID end
    table.sort(ids)
    for _, itemID in ipairs(ids) do
        lines[#lines + 1] = string.format("%s (%d) x%d", bags.ItemLabel(itemID), itemID, restockList()[itemID])
    end
    return lines
end

local function countIn(containers)
    local counts = {}
    for _, record in ipairs(bags.Scan(containers).records) do
        local itemID = record.info and SafeNumber(record.info.itemID)
        if itemID then counts[itemID] = (counts[itemID] or 0) + SafeNumber(record.info.stackCount, 1) end
    end
    return counts
end

-- An empty slot in a general-purpose bag that no split has claimed yet.
local function emptyBagSlot(claimed)
    for _, bag in ipairs(bags.BAGS) do
        if not bags.BagKind(bag) then
            for slot = 1, bags.SlotCount(bag) do
                local key = bag * 1000 + slot
                local info, readable = bags.ItemInfo(bag, slot)
                if not claimed[key] and readable and info == nil then return bag, slot, key end
            end
        end
    end
end

-- Takes part of a stack: split onto the cursor, drop into an empty bag slot.
local function takePart(entry, claimed)
    local api = container()
    local split, pickup = api.SplitContainerItem, api.PickupContainerItem
    if type(split) ~= "function" or type(pickup) ~= "function" or not cursorEmpty() then return false end
    local bag, slot, key = emptyBagSlot(claimed)
    if not bag then return false end
    if not pcall(split, entry.bag, entry.slot, entry.take) then return false end
    local ok = not cursorEmpty() and pcall(pickup, bag, slot)
    -- Anything still held goes back to its slot.
    if not cursorEmpty() then clearCursor() end
    if ok then claimed[key] = true end
    return ok and true or false
end

-- The stacks to take from the bank, smallest first, and what stays short.
function bags:RestockPlan()
    local list = restockList() or {}
    local have = countIn(bags.BAGS)
    local need = {}
    for itemID, want in pairs(list) do
        local short = want - (have[itemID] or 0)
        if short > 0 then need[itemID] = short end
    end
    local stacks = {}
    for _, record in ipairs(bags.Scan(bags.BankContainers()).records) do
        local info = record.info
        local itemID = info and SafeNumber(info.itemID)
        if itemID and need[itemID] and info.isLocked ~= true and not IsSecret(info.isLocked) then
            stacks[#stacks + 1] = { bag = record.bag, slot = record.slot, itemID = itemID,
                count = SafeNumber(info.stackCount, 1) }
        end
    end
    table.sort(stacks, function(a, b)
        if a.count ~= b.count then return a.count < b.count end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    local canSplit = type(container().SplitContainerItem) == "function"
        and type(container().PickupContainerItem) == "function"
    local plan = {}
    for _, stack in ipairs(stacks) do
        local short = need[stack.itemID]
        if short > 0 then
            if stack.count <= short then
                plan[#plan + 1] = stack
                need[stack.itemID] = short - stack.count
            elseif canSplit then
                stack.take = short
                plan[#plan + 1] = stack
                need[stack.itemID] = 0
            end
        end
    end
    return plan, need
end

local function shortText(need)
    local ids, parts = {}, {}
    for itemID, short in pairs(need) do
        if short > 0 then ids[#ids + 1] = itemID end
    end
    table.sort(ids)
    for _, itemID in ipairs(ids) do parts[#parts + 1] = string.format("%s (%d)", bags.ItemLabel(itemID), need[itemID]) end
    return table.concat(parts, ", ")
end

-- Takes items from the bank until the bags hold the restock counts. auto
-- keeps quiet when there is nothing to do (the bank opening).
function bags:Restock(auto)
    if self.moving or not self.active then return 0 end
    if self:RestockCount() == 0 then
        if not auto then bags.Say("the restock list is empty; add items with /auro bags restock <item> <count>.") end
        return 0
    end
    local reason = blocked()
    if reason then
        if not auto then bags.Say(reason) end
        return 0
    end
    local use = container().UseContainerItem
    if type(use) ~= "function" then return 0 end
    local plan, need = self:RestockPlan()
    if #plan == 0 then
        local short = shortText(need)
        if short ~= "" then
            bags.Say("the bank has none of: " .. short .. ".")
        elseif not auto then
            bags.Say("your bags are restocked.")
        end
        return 0
    end
    local claimed = {}
    run("restock", plan, function(entry)
        if entry.take then
            if entry.count <= entry.take then entry.take = nil else return takePart(entry, claimed) end
        end
        if freeIn(bags.BAGS) <= 0 then
            bags.moving.stopped = true
            bags.moving.full = true
            return false
        end
        return pcall(use, entry.bag, entry.slot)
    end, function(job, waiting)
        local n = job.moved
        bags.Say(string.format("restocked from %d bank %s.", n, plural(n, "stack", "stacks")))
        if job.full then bags.Say("your bags are full.") end
        local _, still = bags:RestockPlan()
        local short = shortText(still)
        if short ~= "" and waiting == 0 then bags.Say("still short: " .. short .. ".") end
        if waiting > 0 then
            bags.Say(string.format("could not confirm %d %s; check your bags and the bank.", waiting,
                plural(waiting, "move", "moves")))
        end
    end)
    return #plan
end

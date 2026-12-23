-- Actions on the bags (BAG-04, BAG-08). Sorting is Blizzard's cleanup. Junk
-- is sold with the merchant's own right-click sale, one item per step on a
-- timer (review decision 3), stopping when the merchant closes or combat
-- starts; a sale counts only once the item has left its slot. Items whose
-- quest state cannot be read are kept.
local _, bags = ...
local engine = AuroEngine
local SafeNumber, IsSecret = engine.SafeNumber, engine.IsSecret

local SELL_INTERVAL = 0.2
local CONFIRM_TRIES = 5
local QUEST_WARNING = "some items were kept because their quest state could not be read."

local function container() return rawget(_G, "C_Container") or {} end

-- At a merchant: the event flag, and Blizzard's merchant window shown.
local function atMerchant()
    if not bags.atMerchant then return false end
    local frame = rawget(_G, "MerchantFrame")
    return frame == nil or (type(frame) == "table" and frame:IsShown() and true or false)
end

-- Sorting ----------------------------------------------------------------------------------------

local function sortAPI()
    local sort = container().SortBags or rawget(_G, "SortBags")
    return type(sort) == "function" and sort or nil
end

function bags:CanSort() return sortAPI() ~= nil end

function bags:CanReverseSort() return type(container().SetSortBagsRightToLeft) == "function" end

function bags:Sort()
    local sort = sortAPI()
    if not sort then
        bags.Say("this client has no bag sorting.")
        return false
    end
    if bags.InCombat() then
        bags.Say("the bags can be sorted after combat.")
        return false
    end
    if self:CanReverseSort() then pcall(container().SetSortBagsRightToLeft, self.db.reverseSort and true or false) end
    if not pcall(sort) then
        bags.Say("the bags could not be sorted.")
        return false
    end
    return true
end

-- Junk marks -------------------------------------------------------------------------------------

-- An item's quality from a bag slot holding it (always loaded), else the item API.
local function itemQuality(itemID)
    for _, bag in ipairs(bags.BAGS) do
        for slot = 1, bags.SlotCount(bag) do
            local info = bags.ItemInfo(bag, slot)
            if info and SafeNumber(info.itemID) == itemID then return SafeNumber(info.quality) end
        end
    end
    local items = rawget(_G, "C_Item")
    local get = type(items) == "table" and items.GetItemInfo
    if type(get) ~= "function" then return nil end
    local ok, _, _, quality = pcall(get, itemID)
    return ok and SafeNumber(quality) or nil
end

-- Junk has its own group, and the "By type" order puts it last, so a change
-- reorders the bags too, except in combat, where the order holds still.
function bags:JunkChanged()
    local window = self.window
    if not (window and window:IsShown()) then
        if window then self.stale = true end
        return
    end
    if self.db.compact and (self.db.order == "type" or self.db.group == "kind") and not bags.InCombat() then
        self:Rebuild()
    else
        self:UpdateSlots()
    end
end

-- Whether the item is junk, by its ID alone.
function bags:IsJunkItem(itemID)
    return self:IsJunk({ itemID = itemID, quality = itemQuality(itemID) })
end

-- Flips whether an item is junk: a marked item is unmarked, a poor item is
-- protected, anything else is marked. Returns whether it is junk now.
function bags:ToggleJunk(itemID, link)
    itemID = SafeNumber(tonumber(itemID))
    if not itemID then return nil end
    local marked, protected = self.db.markedJunk, self.db.protectedJunk
    local poor = itemQuality(itemID) == 0
    local junk
    if self:IsJunk({ itemID = itemID, quality = poor and 0 or nil }) then
        marked[itemID] = nil
        if poor then protected[itemID] = true end
        junk = false
    else
        protected[itemID] = nil
        if not poor then marked[itemID] = true end
        -- Junk goes to the Junk group, not to one you put the item in before.
        self.db.itemGroups[itemID] = nil
        junk = true
    end
    local name = (type(link) == "string" and not IsSecret(link)) and link or ("item " .. itemID)
    bags.Say(junk and (name .. " is junk now.") or (name .. " is no longer junk."))
    self:JunkChanged()
    return junk
end

local function cursorInfo()
    local get = rawget(_G, "GetCursorInfo")
    if type(get) ~= "function" then return nil end
    local ok, kind, itemID, link = pcall(get)
    if not ok or IsSecret(kind) then return nil end
    return kind, itemID, link
end

function bags:CursorHasItem()
    return cursorInfo() == "item"
end

-- The item on the cursor (ID and link), sent back to where it came from.
function bags:TakeCursorItem()
    local kind, itemID, link = cursorInfo()
    itemID = SafeNumber(itemID)
    if kind ~= "item" or not itemID then return nil end
    local clear = rawget(_G, "ClearCursor")
    if type(clear) == "function" then clear() end
    return itemID, link
end

function bags:DropJunk()
    local itemID, link = self:TakeCursorItem()
    if not itemID then return false end
    self:ToggleJunk(itemID, link)
    return true
end

function bags:ToggleJunkProtection(itemID)
    itemID = tonumber(itemID)
    if not itemID or itemID < 1 or itemID % 1 ~= 0 then
        bags.Say("use /auro bags protect <item ID> with a valid item ID.")
        return nil
    end
    local protected = self.db.protectedJunk
    protected[itemID] = not protected[itemID] and true or nil
    local state = protected[itemID] == true
    bags.Say(string.format("item %d %s.", itemID, state and "is never junk now" or "can be junk again"))
    self:JunkChanged()
    return state
end

-- Selling ----------------------------------------------------------------------------------------

-- Junk with a sale value, in bag order, and whether any quest state was
-- unreadable. Bags told not to sell junk (Roles.lua) are left out.
function bags:JunkList()
    local list, unknownQuest = {}, false
    for _, bag in ipairs(bags.BAGS) do
        for slot = 1, bags.KeepsJunk(bag) and 0 or bags.SlotCount(bag) do
            local info = bags.ItemInfo(bag, slot)
            if info and self:IsJunk(info) and info.hasNoValue ~= true and info.isLocked ~= true then
                local mayBeQuest, unknown = bags.MayBeQuestItem(bag, slot)
                if unknown then unknownQuest = true end
                if not mayBeQuest then
                    list[#list + 1] = { bag = bag, slot = slot, itemID = SafeNumber(info.itemID),
                        value = bags.SellPrice(info) }
                end
            end
        end
    end
    return list, unknownQuest
end

function bags:CountJunk()
    local list, unknown = self:JunkList()
    return #list, unknown
end

local function warnQuest(result)
    if result and result.warnedQuest then return end
    bags.Say(QUEST_WARNING)
    if result then result.warnedQuest = true end
end

-- Sales not yet seen: UseContainerItem returns before the server answers,
-- and may do nothing at all.
local function pending(result)
    local waiting = 0
    for _, entry in ipairs(result.attempted) do
        if not entry.done then
            local info, readable = bags.ItemInfo(entry.bag, entry.slot)
            if not readable and info == nil then
                waiting = waiting + 1
            elseif not info or SafeNumber(info.itemID) ~= entry.itemID then
                entry.done = true
                result.sold, result.value = result.sold + 1, result.value + entry.value
            elseif IsSecret(info.isLocked) or info.isLocked == true then
                waiting = waiting + 1
            end
        end
    end
    return waiting
end

local function finish(quiet)
    local result = bags.selling
    if not result then return end
    local waiting = pending(result)
    if waiting > 0 and result.tries < CONFIRM_TRIES then
        result.tries = result.tries + 1
        bags.handle:After(SELL_INTERVAL, function() finish(quiet) end)
        return
    end
    bags.selling = nil
    if result.sold > 0 then
        local value = result.value > 0 and (" for " .. bags.FormatMoney(result.value)) or ""
        bags.Say(string.format("sold %d junk %s%s.", result.sold, result.sold == 1 and "item" or "items", value))
    elseif not quiet and waiting == 0 then
        bags.Say("no junk was sold.")
    end
    if waiting > 0 then
        bags.Say(string.format("could not confirm %d %s; check your bags and the merchant.", waiting,
            waiting == 1 and "sale" or "sales"))
    end
    bags:UpdateHeader()
end

-- Sells every junk item to the open merchant; auto keeps quiet when there
-- is nothing to do (the merchant auto-sell). Returns how many it will try.
function bags:SellJunk(auto)
    if self.selling then return 0 end
    if not atMerchant() then
        if not auto then bags.Say("open a merchant to sell junk.") end
        return 0
    end
    if bags.InCombat() then
        if not auto then bags.Say("junk can be sold after combat.") end
        return 0
    end
    local use = container().UseContainerItem
    if type(use) ~= "function" then return 0 end
    local list, unknownQuest = self:JunkList()
    if unknownQuest then warnQuest() end
    if #list == 0 then
        if not auto and not unknownQuest then bags.Say("no junk to sell.") end
        return 0
    end
    self.selling = { sold = 0, value = 0, tries = 0, attempted = {}, warnedQuest = unknownQuest }
    local index = 0
    local function step()
        if not bags.selling then return end
        index = index + 1
        local entry = list[index]
        if not entry or not atMerchant() or bags.InCombat() then return finish(auto) end
        -- The bags may have changed since the list was made: sell only the same item.
        local info = bags.ItemInfo(entry.bag, entry.slot)
        if info and SafeNumber(info.itemID) == entry.itemID and bags:IsJunk(info) and info.isLocked ~= true then
            local mayBeQuest, unknown = bags.MayBeQuestItem(entry.bag, entry.slot)
            if unknown then warnQuest(bags.selling) end
            if not mayBeQuest and pcall(use, entry.bag, entry.slot) then
                local attempted = bags.selling.attempted
                attempted[#attempted + 1] = entry
            end
        end
        bags.handle:After(SELL_INTERVAL, step)
    end
    step()
    return #list
end

-- The module turned off mid-sale: its timers are gone, so is the sale.
function bags:StopSelling()
    self.selling = nil
end

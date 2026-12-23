-- Groups (BAG-14, BAG-17): the grid under headings, by kind of item or by bag.
--
-- By kind: AuroUI's own groups (Equipment, Food and drink, Consumables and so
-- on) and the player's. An item's group is, in this order: the one the player
-- dropped it on, Junk, the first of the player's groups whose search finds it,
-- Quest, then its item class. The player can put the groups in any order; the
-- empty slots always come last. By bag: one group per bag, with its role.
--
-- Only the display changes: nothing moves in the bags.
local _, bags = ...
local engine = AuroEngine
local UI, Skin, Pixel = engine.UI, engine.Skin, engine.Pixel
local SafeNumber = engine.SafeNumber

-- In their default order.
bags.GROUPS = {
    { key = "equipment", label = "Equipment" },
    { key = "food", label = "Food and drink" },
    { key = "consumable", label = "Consumables" },
    { key = "trade", label = "Trade goods" },
    { key = "quest", label = "Quest" },
    { key = "other", label = "Other" },
    { key = "junk", label = "Junk" },
}
local EMPTY = { key = "empty", label = "Empty" }
local OWN = "own:"

-- Item classes by group: weapons and armor, consumables, then trade goods,
-- reagents, recipes and gems; quest items; the rest is Other.
local BY_CLASS = { [2] = "equipment", [4] = "equipment", [0] = "consumable", [7] = "trade", [5] = "trade",
    [9] = "trade", [3] = "trade", [12] = "quest" }

-- The list -------------------------------------------------------------------------------------------

local function known(db)
    local groups = {}
    for _, group in ipairs(bags.GROUPS) do groups[group.key] = group end
    for _, own in ipairs(db.ownGroups) do
        groups[OWN .. own.label] = { key = OWN .. own.label, label = own.label, query = own.query, own = true }
    end
    return groups
end

-- Every group in the player's order, without the empty slots. A group the
-- saved order lacks goes in its default place; the player's own go first.
function bags:GroupList()
    local db = self.db
    local groups, list, placed = known(db), {}, {}
    for _, key in ipairs(db.groupOrder) do
        if groups[key] and not placed[key] then
            list[#list + 1], placed[key] = groups[key], true
        end
    end
    local previous
    for _, group in ipairs(bags.GROUPS) do
        if not placed[group.key] then
            local index = 1
            for i, other in ipairs(list) do
                if previous and other.key == previous then index = i + 1 end
            end
            table.insert(list, index, group)
        end
        previous = group.key
    end
    local front = 1
    for _, own in ipairs(db.ownGroups) do
        local key = OWN .. own.label
        if not placed[key] then
            table.insert(list, front, groups[key])
            front, placed[key] = front + 1, true
        end
    end
    return list
end

function bags:FindGroup(key)
    if key == EMPTY.key then return EMPTY end
    return known(self.db)[key]
end

-- Grouping ------------------------------------------------------------------------------------------

-- The group key of a slot; list is the result of GroupList.
function bags:GroupOf(record, list)
    local info = record.info
    if not info then return EMPTY.key end
    local itemID = SafeNumber(info.itemID)
    local chosen = itemID and self.db.itemGroups[itemID]
    if chosen and self:FindGroup(chosen) then return chosen end
    if self:IsJunk(info) then return "junk" end
    for _, group in ipairs(list or self:GroupList()) do
        if group.query and group.query ~= ""
            and bags.MatchesQuery(bags.ParseQuery(group.query), info, record.bag, record.slot) then
            return group.key
        end
    end
    if bags.QuestInfo(record.bag, record.slot) then return "quest" end
    if bags.IsFood(info) then return "food" end
    local class = bags.ItemClass(info)
    return class and BY_CLASS[class.class] or "other"
end

-- Puts item records in group order, keeping their order inside each group.
function bags:GroupByKind(records)
    local list, inGroup = self:GroupList(), {}
    for _, record in ipairs(records) do
        record.group = self:GroupOf(record, list)
        local members = inGroup[record.group] or {}
        inGroup[record.group] = members
        members[#members + 1] = record
    end
    local index = 0
    for _, group in ipairs(list) do
        for _, record in ipairs(inGroup[group.key] or {}) do
            index = index + 1
            records[index] = record
        end
    end
    return records
end

-- Where each group starts in a display list: index -> group key.
function bags.GroupBreaks(visual)
    local breaks, last = nil, nil
    for i, record in ipairs(visual) do
        if record.group and record.group ~= last then
            breaks = breaks or {}
            breaks[i], last = record.group, record.group
        end
    end
    return breaks
end

-- Changing the groups -------------------------------------------------------------------------------

function bags:Regroup()
    self:RefreshGroupPanel()
    if not self.window then return end
    if self.window:IsShown() then return self:Rebuild() end
    self.stale = true
    self:RefreshOthers()
end

-- Changes how the grid is grouped or ordered, from the View menu.
function bags:SetView(key, value)
    self.db[key] = value
    -- Groups and orders need the one-bag grid.
    if key == "group" and value ~= "none" or key == "order" and value ~= "bag" then self.db.compact = true end
    self:Regroup()
end

-- Puts a group at a place in the order. Returns whether it moved.
function bags:PlaceGroup(key, to)
    local list = self:GroupList()
    for i, group in ipairs(list) do
        if group.key == key then
            if i == to or not list[to] then return false end
            table.insert(list, to, table.remove(list, i))
            for place, moved in ipairs(list) do self.db.groupOrder[place] = moved.key end
            for place = #list + 1, #self.db.groupOrder do self.db.groupOrder[place] = nil end
            self:Regroup()
            return true
        end
    end
    return false
end

-- Moves a group up (-1) or down (1).
function bags:MoveGroup(key, by)
    for i, group in ipairs(self:GroupList()) do
        if group.key == key then return self:PlaceGroup(key, i + by) end
    end
    return false
end

local function trim(text) return type(text) == "string" and text:match("^%s*(.-)%s*$") or "" end

-- A new group, first in the list. query is the search that fills it; without
-- one it holds only the items dropped on it. Returns its key, or nil and why.
function bags:AddGroup(label, query)
    label, query = trim(label), trim(query)
    if label == "" then return nil, "give the group a name." end
    for _, group in pairs(known(self.db)) do
        if group.label:lower() == label:lower() then return nil, "there already is a group called " .. label .. "." end
    end
    self.db.ownGroups[#self.db.ownGroups + 1] = { label = label, query = query }
    if #self.db.groupOrder > 0 then table.insert(self.db.groupOrder, 1, OWN .. label) end
    self:SetView("group", "kind")
    return OWN .. label
end

-- Forgets one of the player's groups; its items go back where they belong.
function bags:RemoveGroup(label)
    label = trim(label):lower()
    for i, own in ipairs(self.db.ownGroups) do
        if own.label:lower() == label then
            local key = OWN .. own.label
            table.remove(self.db.ownGroups, i)
            for place = #self.db.groupOrder, 1, -1 do
                if self.db.groupOrder[place] == key then table.remove(self.db.groupOrder, place) end
            end
            for itemID, group in pairs(self.db.itemGroups) do
                if group == key then self.db.itemGroups[itemID] = nil end
            end
            self:Regroup()
            return own.label
        end
    end
end

-- Puts an item in a group for good; nil forgets that, and any junk mark, so
-- it shows where it would by itself. Junk follows:
-- an item put in Junk is junk (it sells at merchants), and a junk item put in
-- another group no longer is.
function bags:AssignItem(itemID, link, key)
    local group = key and self:FindGroup(key)
    if key and (not group or key == EMPTY.key) then return false end
    if not key then
        self.db.markedJunk[itemID], self.db.protectedJunk[itemID] = nil, nil
    elseif (key == "junk") ~= self:IsJunkItem(itemID) then
        self:ToggleJunk(itemID, link)
    end
    self.db.itemGroups[itemID] = key ~= "junk" and key or nil
    local name = type(link) == "string" and not engine.IsSecret(link) and link or bags.ItemLabel(itemID)
    if not key then
        bags.Say(name .. " is back in its own group.")
    elseif key ~= "junk" then
        bags.Say(name .. " now shows in " .. group.label .. ".")
    end
    self:Regroup()
    return true
end

-- Every change to the groups undone; junk marks stay.
function bags:ResetGroups()
    for _, key in ipairs({ "groupOrder", "ownGroups", "itemGroups" }) do
        for entry in pairs(self.db[key]) do self.db[key][entry] = nil end
    end
    self:Regroup()
end

-- Headings ------------------------------------------------------------------------------------------

local headingKeys = setmetatable({}, { __mode = "k" })

local function bagOf(key) return tonumber(key:match("^bag:(%-?%d+)$")) end

function bags:GroupLabel(key)
    local bag = bagOf(key)
    if not bag then
        local group = self:FindGroup(key)
        return group and group.label or ""
    end
    local role = bags.RoleText(bag)
    return (bags.BankTabName(bag) or bags.BagName(bag)) .. (role and (": " .. role) or "")
end

-- An item dropped on a heading: into that group, or into that bag.
local function drop(heading)
    local key = headingKeys[heading]
    if not key or not bags:CursorHasItem() then return false end
    local bag = bagOf(key)
    if bag then
        bags:PutInBag(bag)
    elseif key ~= EMPTY.key then
        local itemID, link = bags:TakeCursorItem()
        if itemID then bags:AssignItem(itemID, link, key) end
    end
    return true
end

local function click(heading)
    if drop(heading) then return end
    heading:HideHint()
    local key = headingKeys[heading]
    local bag = bagOf(key)
    if bag then bags:OpenBagMenu(heading, bag) else bags:OpenGroupMenu(heading, key) end
end

local function hint(heading)
    local key = headingKeys[heading]
    local bag = bagOf(key)
    if bag then
        if not bags.HasBagMenu(bag) then return "" end
        return bags.CanHaveRole(bag) and "Click to choose what goes in this bag. Drop an item here to put it in."
            or "Click for sorting and junk options. Drop an item here to put it in."
    end
    if key == EMPTY.key then return "" end
    if key == "junk" then return "Click to move this group. Drop an item here to mark it as junk." end
    local group = bags:FindGroup(key)
    local text = "Click to move this group. Drop an item here to always show it in this group."
    if group and group.query and group.query ~= "" then text = "Search: " .. group.query .. ". " .. text end
    return text
end

-- The view's heading number i, naming the group.
function bags:Heading(view, i, key)
    local heading = view.headings[i]
    if not heading then
        heading = CreateFrame("Button", nil, view.grid)
        heading.label = UI.Text(heading, "", "small", "muted")
        heading.label:SetPoint("LEFT", Pixel:Px(1), 0)
        heading:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        heading:SetScript("OnClick", click)
        heading:SetScript("OnReceiveDrag", drop)
        heading:SetScript("OnEnter", function(self) Skin:Text(self.label, "text") end)
        heading:SetScript("OnLeave", function(self) Skin:Text(self.label, "muted") end)
        UI.Tooltip(heading, function() return bags:GroupLabel(headingKeys[heading]) end,
            function() return hint(heading) end)
        view.headings[i] = heading
    end
    headingKeys[heading] = key
    heading.label:SetText(self:GroupLabel(key))
    return heading
end

-- The bags' menus: View (how the grid is grouped and sorted), a group's and
-- a bag's. They use the client's own menus; without them, the settings page
-- opens instead.
local addonName, bags = ...
local engine = AuroEngine

bags.GROUPINGS = { { value = "none", label = "No groups" }, { value = "kind", label = "By kind" },
    { value = "bag", label = "By bag" } }
bags.ORDERS = { { value = "bag", label = "Bag order" }, { value = "type", label = "By type" },
    { value = "quality", label = "By quality" }, { value = "level", label = "By item level" },
    { value = "name", label = "By name" } }

local function openMenu(owner, build)
    local util = rawget(_G, "MenuUtil")
    if type(util) ~= "table" or type(util.CreateContextMenu) ~= "function" then
        engine:SelectOptionsPage(addonName)
        engine:ToggleOptions(true)
        return
    end
    util.CreateContextMenu(owner, function(_, root) build(root) end)
end

-- Keeps the menu open after a click, to press it again.
local function stay()
    local responses = rawget(_G, "MenuResponse")
    return type(responses) == "table" and responses.Refresh or nil
end

local function radios(root, title, key, choices)
    root:CreateTitle(title)
    for _, choice in ipairs(choices) do
        root:CreateRadio(choice.label, function() return bags.db[key] == choice.value end,
            function() bags:SetView(key, choice.value) end)
    end
end

local function checkbox(root, label, key)
    root:CreateCheckbox(label, function() return bags.db[key] == true end,
        function() bags:SetView(key, not bags.db[key]) end)
end

local function groupButtons(menu, group)
    menu:CreateButton("Move up", function()
        bags:MoveGroup(group.key, -1)
        return stay()
    end)
    menu:CreateButton("Move down", function()
        bags:MoveGroup(group.key, 1)
        return stay()
    end)
    if group.own then
        menu:CreateButton("Remove this group", function()
            if bags:RemoveGroup(group.label) then bags.Say("removed the " .. group.label .. " group.") end
        end)
    end
end

local function addGroup(label, query)
    local key, problem = bags:AddGroup(label, query)
    if not key then bags.Say(problem) end
    return key
end

-- "New group: potion", from the search box; without a search it says how.
local function newGroup(root)
    local query = bags.window.search:GetText() or ""
    if query:match("%S") then
        root:CreateButton("New group: " .. query, function()
            if addGroup(query, query) then bags.window.search:SetText("") end
        end)
    else
        root:CreateButton("New group from a search", function()
            bags.Say("type a search first, then choose this again. For an empty group to drop items on, use "
                .. "/auro bags group <name>.")
        end)
    end
end

-- The groups an item can go in, for the item dropped on the View button.
local function itemMenu(root, itemID, link)
    root:CreateTitle("Show " .. bags.ItemLabel(itemID) .. " in")
    root:CreateRadio("Its own group", function()
        local db = bags.db
        return not (db.itemGroups[itemID] or db.markedJunk[itemID] or db.protectedJunk[itemID])
    end, function() bags:AssignItem(itemID, link, nil) end)
    for _, group in ipairs(bags:GroupList()) do
        root:CreateRadio(group.label, function()
            if group.key == "junk" then return bags.db.markedJunk[itemID] == true end
            return bags.db.itemGroups[itemID] == group.key
        end, function()
            bags:AssignItem(itemID, link, group.key)
            if bags.db.group ~= "kind" then bags:SetView("group", "kind") end
        end)
    end
end

function bags:OpenViewMenu(owner)
    local itemID, link = self:TakeCursorItem()
    if itemID then
        return openMenu(owner, function(root) itemMenu(root, itemID, link) end)
    end
    openMenu(owner, function(root)
        radios(root, "Group", "group", bags.GROUPINGS)
        radios(root, "Sort", "order", bags.ORDERS)
        root:CreateDivider()
        checkbox(root, "Collapse empty slots", "collapseEmpty")
        checkbox(root, "Small groups side by side", "packGroups")
        root:CreateDivider()
        local list = root:CreateButton("Arrange groups")
        for _, group in ipairs(bags:GroupList()) do groupButtons(list:CreateButton(group.label), group) end
        newGroup(root)
    end)
end

-- A heading's menu; the empty slots have none.
function bags:OpenGroupMenu(owner, key)
    local group = key ~= "empty" and self:FindGroup(key)
    if not group then return end
    openMenu(owner, function(root)
        root:CreateTitle(group.label)
        groupButtons(root, group)
    end)
end

-- A bag's role and what the cleanup and junk selling leave alone.
function bags:OpenBagMenu(owner, bag)
    if not bags.HasBagMenu(bag) then return end
    openMenu(owner, function(root)
        root:CreateTitle(bags.BagName(bag))
        if bags.CanHaveRole(bag) then
            root:CreateTitle("Use this bag for")
            for _, role in ipairs(bags.ROLES) do
                root:CreateCheckbox(bags.RoleLabel(role), function() return bags.HasRole(bag, role) end,
                    function() bags.SetRole(bag, role, not bags.HasRole(bag, role)) end)
            end
            root:CreateDivider()
        end
        root:CreateCheckbox("Leave out when sorting", function() return bags.SkipsSort(bag) end,
            function() bags.SetSkipsSort(bag, not bags.SkipsSort(bag)) end)
        root:CreateCheckbox("Never sell junk from it", function() return bags.KeepsJunk(bag) end,
            function() bags.SetKeepsJunk(bag, not bags.KeepsJunk(bag)) end)
        root:CreateDivider()
        root:CreateButton("Sort bags now", function() bags:Sort() end)
    end)
end

-- The Groups window (BAG-19), beside the bags: every group in one list. Drag
-- a row, or use its arrows, to put the groups in order; add one with a name
-- and, if you like, the search that fills it; remove your own with the X.
local addonName, bags = ...
local engine = AuroEngine
local UI, Skin = engine.UI, engine.Skin

local WIDTH, PAD, ROW, GAP, TOP, FOOT = 260, 12, 22, 2, 58, 92
local window
local rowGroups = setmetatable({}, { __mode = "k" })

-- Dragging: the list follows the pointer once the button is released.
local function dragStart(row)
    window.dragged = rowGroups[row].key
    Skin:Flat(row, "hover", "accent")
end

local function dragStop()
    local key = window.dragged
    window.dragged = nil
    if not key then return end
    for i, row in ipairs(window.rows) do
        if row:IsShown() and row:IsMouseOver() then
            bags:PlaceGroup(key, i)
            break
        end
    end
    bags:RefreshGroupPanel()
end

local function rowAt(i)
    local row = window.rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, window)
    row:SetHeight(ROW)
    row:SetPoint("TOPLEFT", PAD, -(TOP + (i - 1) * (ROW + GAP)))
    row:SetPoint("RIGHT", -PAD, 0)
    Skin:Flat(row, "control", "border")
    row.label = UI.Text(row, "", "label", "text")
    row.label:SetPoint("LEFT", 8, 0)
    row.label:SetPoint("RIGHT", -72, 0)
    row.label:SetWordWrap(false)
    row.remove = UI.IconButton(row, "close", ROW - 4, function()
        local group = rowGroups[row]
        if bags:RemoveGroup(group.label) then bags.Say("removed the " .. group.label .. " group.") end
        bags:RefreshGroupPanel()
    end)
    row.remove:SetPoint("RIGHT", -2, 0)
    UI.Tooltip(row.remove, "Remove", "Forgets this group. Its items go back to where they belong.")
    local function move(icon, by, title)
        local button = UI.IconButton(row, icon, ROW - 4, function()
            bags:MoveGroup(rowGroups[row].key, by)
            bags:RefreshGroupPanel()
        end)
        UI.Tooltip(button, title, "Or drag the row.")
        return button
    end
    row.down = move("chevron_right", 1, "Move down")
    row.down.icon:SetRotation(-math.pi / 2)
    row.down:SetPoint("RIGHT", row.remove, "LEFT", -2, 0)
    row.up = move("chevron_left", -1, "Move up")
    row.up.icon:SetRotation(-math.pi / 2)
    row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", dragStart)
    row:SetScript("OnDragStop", dragStop)
    window.rows[i] = row
    return row
end

function bags:RefreshGroupPanel()
    if not window or not window:IsShown() then return end
    local list = self:GroupList()
    for i, group in ipairs(list) do
        local row = rowAt(i)
        rowGroups[row] = group
        Skin:Flat(row, "control", "border")
        row.label:SetText(group.label)
        Skin:Text(row.label, group.own and "accent" or "text")
        row.up:SetEnabled(i > 1)
        row.down:SetEnabled(i < #list)
        row.remove:SetShown(group.own == true)
        row:Show()
    end
    for i = #list + 1, #window.rows do window.rows[i]:Hide() end
    window:SetHeight(TOP + #list * (ROW + GAP) + FOOT)
end

local function add()
    local name, query = window.name:GetText(), window.query:GetText()
    local key, problem = bags:AddGroup(name, query)
    if not key then return bags.Say(problem) end
    window.name:SetText("")
    window.query:SetText("")
    window.name:ClearFocus()
    window.query:ClearFocus()
    bags:RefreshGroupPanel()
end

local function build()
    window = UI.Window("AuroBagsGroups", WIDTH, 300, "Groups", "HIGH")
    engine.Appearance:SetOwner(window, addonName)
    window.rows = {}
    window.hint = UI.Text(window, "Drag to change the order", "small", "muted")
    window.hint:SetPoint("TOPLEFT", PAD, -40)
    window.name = UI.EditBox(window, 110, 22, "New group")
    window.name:SetPoint("BOTTOMLEFT", PAD, 52)
    window.query = UI.EditBox(window, 110, 22, "Search (optional)")
    window.query:SetPoint("LEFT", window.name, "RIGHT", 6, 0)
    window.query:SetPoint("RIGHT", -PAD, 0)
    UI.Tooltip(window.query, "Search", "Fills the group: part of a name, or keywords such as food, gear, trade "
        .. "or rare+. Leave it empty for a group that holds only what you drop on it.")
    window.name:SetScript("OnEnterPressed", add)
    window.query:SetScript("OnEnterPressed", add)
    window.add = UI.Button(window, "Add group", 110, 24, add)
    window.add:SetPoint("BOTTOMLEFT", PAD, PAD)
    window:SetScript("OnShow", function() bags:RefreshGroupPanel() end)
    bags.groupPanel = window
end

-- Opens the window beside the bags, grouped by kind so changes show at once.
-- query fills the search box, for a new group.
function bags:ShowGroupPanel(query)
    if not window then build() end
    if self.db.group ~= "kind" or not self.db.compact then self:SetView("group", "kind") end
    bags.BesideWindow(window)
    window:Show()
    if query and query ~= "" then
        window.name:SetText(query)
        window.query:SetText(query)
    end
    self:RefreshGroupPanel()
end

function bags:HideGroupPanel()
    if window then window:Hide() end
end

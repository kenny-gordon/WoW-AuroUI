-- A flat, virtualized list for module windows (AuroAlts, AuroGuild): a fixed
-- pool of rows redrawn as it scrolls, optional sortable column headers and a
-- thin scroll bar. Rows are plain tables; the list never owns data.
-- Colors are skin roles and the type sizes are the engine's.
local _, engine = ...
local UI, Skin, Media = engine.UI, engine.Skin, engine.Media
local List = {}
engine.List = List

local HEADER_H, BAR_W, CELL_GAP = 22, 4, 10
local mt = { __index = List }

local function px(n, region) return engine.Pixel:Px(n, region) end

local function fill(region, role, alpha)
    local texture = region:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints(region)
    Skin:Texture(texture, role, alpha)
    return texture
end

-- Column widths: each column starts at its width (40 for the flex column)
-- and grows to fit its widest text (need). When the list is too narrow the
-- growth is shared out so the columns stay inside it; the flex column takes
-- what is left.
local function widths(columns, width, need)
    need = need or {}
    local base, grow, used, growth, flex = {}, {}, 0, 0, nil
    for i, column in ipairs(columns) do
        if not column.width then flex = i end
        base[i] = column.width or math.min(160, math.max(40, need[i] or 0))
        grow[i] = math.max(0, (need[i] or 0) - base[i])
        used, growth = used + base[i] + (i > 1 and CELL_GAP or 0), growth + grow[i]
    end
    local share = growth > 0 and math.max(0, math.min(1, (width - used) / growth)) or 0
    local sizes, total = {}, 0
    for i in ipairs(columns) do
        sizes[i] = math.floor(base[i] + grow[i] * share)
        total = total + sizes[i] + (i > 1 and CELL_GAP or 0)
    end
    if flex and total < width then sizes[flex] = sizes[flex] + (width - total) end
    local result, x = {}, 0
    for i in ipairs(columns) do
        result[i] = { x = x, width = sizes[i] }
        x = x + sizes[i] + CELL_GAP
    end
    return result
end
List.Widths = widths

-- spec: rowHeight, columns ({ label, width?, align?, sortKey? }), header,
-- build(row, list) and fill(row, item, list) in place of the default cells,
-- onSort(sortKey), empty (the text when there are no rows).
function List.Create(parent, spec)
    local self = setmetatable({ spec = spec, items = {}, rows = {}, offset = 0 }, mt)
    self.rowHeight = spec.rowHeight or 24
    self.columns = spec.columns or { { label = "" } }
    local frame = CreateFrame("Frame", nil, parent)
    self.frame = frame

    local top = 0
    if spec.header then
        local header = CreateFrame("Frame", nil, frame)
        header:SetPoint("TOPLEFT")
        header:SetPoint("TOPRIGHT")
        header:SetHeight(HEADER_H)
        local rule = header:CreateTexture(nil, "ARTWORK")
        rule:SetPoint("BOTTOMLEFT")
        rule:SetPoint("BOTTOMRIGHT")
        rule:SetHeight(px(1, header))
        Skin:Texture(rule, "line")
        header.cells = {}
        self.header = header
        top = HEADER_H
    end

    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", 0, -top)
    body:SetPoint("BOTTOMRIGHT")
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(_, delta) self:Scroll(-delta * 3) end)
    self.body = body

    local bar = CreateFrame("Slider", nil, frame)
    bar:SetOrientation("VERTICAL")
    bar:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -2)
    bar:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 2)
    bar:SetWidth(BAR_W)
    bar:EnableMouse(true)
    fill(bar, "control")
    bar.thumb = bar:CreateTexture(nil, "OVERLAY")
    bar.thumb:SetSize(BAR_W, 40)
    Skin:Texture(bar.thumb, "accent")
    bar:SetThumbTexture(bar.thumb)
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    bar:SetObeyStepOnDrag(true)
    bar:SetScript("OnValueChanged", function(_, value)
        if self.syncing then return end
        self.offset = math.floor(value + 0.5)
        self:Render()
    end)
    bar:Hide()
    self.bar = bar

    self.emptyText = UI.Text(body, spec.empty or "Nothing to show.", "label", "muted")
    self.emptyText:SetPoint("TOPLEFT", 24, -32)
    self.emptyText:SetPoint("TOPRIGHT", -24, -32)
    self.emptyText:SetJustifyH("CENTER")
    self.emptyText:SetWordWrap(true)
    self.emptyText:Hide()

    frame:SetScript("OnSizeChanged", function() self:Layout() end)
    return self
end

-- The full width of a text in one type size, from a hidden unbounded string.
function List.TextWidth(owner, cache, size, text)
    if type(text) == "number" then text = tostring(text) end
    if type(text) ~= "string" or text == "" then return 0 end
    local measurer = cache[size]
    if not measurer then
        measurer = UI.Text(owner, "", size)
        measurer:SetPoint("TOPLEFT")
        measurer:SetAlpha(0)
        cache[size] = measurer
    end
    local widest = 0
    for line in (text .. "\n"):gmatch("(.-)\n") do
        measurer:SetText(line)
        local width = measurer.GetUnboundedStringWidth and measurer:GetUnboundedStringWidth()
            or measurer:GetStringWidth()
        widest = math.max(widest, engine.SafeNumber(width, 0))
    end
    return math.ceil(widest) + 2
end

local function textWidth(self, size, text)
    self.measurers = self.measurers or {}
    return List.TextWidth(self.frame, self.measurers, size, text)
end

-- The widest header and cell of every column, so no text is cut short.
function List:Measure()
    local need = {}
    for i, column in ipairs(self.columns) do
        need[i] = textWidth(self, "small", column.label) + (column.sortKey and 14 or 0)
    end
    for _, item in ipairs(self.items) do
        if item.cells then
            local lead = (item.indent or 0) * 16 + (item.icon and (self.rowHeight - 8 + 6) or 0)
            for i in ipairs(self.columns) do
                local width = textWidth(self, "label", item.cells[i]) + (i == 1 and lead or 0)
                if width > need[i] then need[i] = width end
            end
        end
    end
    self.need = need
end

-- The list width at which every column shows its text in full.
function List:NeededWidth()
    local total = 18 + BAR_W
    for i, column in ipairs(self.columns) do
        total = total + math.max(column.width or 40, self.need and self.need[i] or 0) + (i > 1 and CELL_GAP or 0)
    end
    return total
end

function List:SetColumns(columns)
    self.columns = columns
    self.need = nil
    self:Layout()
end

function List:SetSort(sort)
    self.sort = sort
    self:LayoutHeader()
end

function List:SetEmptyText(text) self.emptyText:SetText(text) end

function List:Visible()
    return math.max(1, math.floor(engine.SafeNumber(self.body:GetHeight(), 0) / self.rowHeight))
end

function List:MaxOffset() return math.max(0, #self.items - self:Visible()) end

function List:Scroll(delta) self:SetOffset(self.offset + delta) end

function List:SetOffset(offset)
    offset = math.max(0, math.min(self:MaxOffset(), math.floor(offset)))
    if offset == self.offset then return end
    self.offset = offset
    self:Render()
end

-- Replaces the rows; keepScroll leaves the scroll position (clamped) alone.
function List:SetItems(items, keepScroll)
    self.items = items or {}
    if not keepScroll then self.offset = 0 end
    self:Measure()
    self:Layout()
end

local function headerCell(self, index)
    local cell = self.header.cells[index]
    if cell then return cell end
    cell = CreateFrame("Button", nil, self.header)
    cell:SetHeight(HEADER_H)
    cell.label = UI.Text(cell, "", "small", "muted")
    cell.label:SetPoint("LEFT")
    cell.label:SetPoint("RIGHT")
    cell.label:SetWordWrap(false)
    cell.arrow = UI.Glyph(cell, "expand_more", 12, "accent")
    cell.arrow:Hide()
    cell:SetScript("OnEnter", function(button)
        if button.sortKey then Skin:Text(button.label, "text") end
    end)
    cell:SetScript("OnLeave", function(button) button:Paint() end)
    cell:SetScript("OnClick", function(button)
        if button.sortKey and self.spec.onSort then self.spec.onSort(button.sortKey) end
    end)
    function cell.Paint(button)
        local active = button.sortKey ~= nil and self.sort ~= nil and self.sort.key == button.sortKey
        Skin:Text(button.label, active and "accent" or "muted")
        button.arrow:SetShown(active)
        if active then
            button.arrow:SetTexture(Media.ICON_PATH .. (self.sort.desc and "expand_more" or "expand_less") .. ".tga")
        end
    end
    self.header.cells[index] = cell
    return cell
end

local function bodyWidth(self) return engine.SafeNumber(self.body:GetWidth(), 0) - 18 - BAR_W end

function List:LayoutHeader()
    if not self.header then return end
    local sizes = widths(self.columns, bodyWidth(self), self.need)
    for i, column in ipairs(self.columns) do
        local cell = headerCell(self, i)
        cell:ClearAllPoints()
        cell:SetPoint("LEFT", self.header, "LEFT", 8 + sizes[i].x, 0)
        cell:SetWidth(sizes[i].width)
        cell.label:SetText(column.label or "")
        cell.label:SetJustifyH(column.align or "LEFT")
        cell.arrow:ClearAllPoints()
        local labelWidth = engine.SafeNumber(cell.label:GetStringWidth(), 0)
        if column.align == "RIGHT" then
            cell.arrow:SetPoint("RIGHT", cell.label, "RIGHT", -(labelWidth + 2), 0)
        else
            cell.arrow:SetPoint("LEFT", cell.label, "LEFT", labelWidth + 2, 0)
        end
        cell.sortKey = column.sortKey
        cell:Paint()
        cell:Show()
    end
    for i = #self.columns + 1, #self.header.cells do self.header.cells[i]:Hide() end
end

-- The default row: an optional icon, then one text cell per column.
local function buildCells(row, list)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(list.rowHeight - 8, list.rowHeight - 8)
    Media:CropIcon(row.icon)
    row.cells = {}
    row.bar = CreateFrame("Frame", nil, row)
    row.bar:SetHeight(3)
    fill(row.bar, "control")
    row.bar.fill = row.bar:CreateTexture(nil, "ARTWORK")
    row.bar.fill:SetPoint("TOPLEFT")
    row.bar.fill:SetPoint("BOTTOMLEFT")
    Skin:Texture(row.bar.fill, "accent")
    row.bar:Hide()
end

local function cellAt(row, index)
    local cell = row.cells[index]
    if not cell then
        cell = UI.Text(row, "", "label")
        cell:SetWordWrap(false)
        row.cells[index] = cell
    end
    return cell
end

local function fillCells(row, item, list)
    local sizes = list.widths
    local indent, iconWidth = (item.indent or 0) * 16, 0
    if item.icon then
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", row, "LEFT", 8 + indent, 0)
        row.icon:SetTexture(item.icon)
        row.icon:Show()
        iconWidth = list.rowHeight - 8 + 6
    else
        row.icon:Hide()
    end
    for i, column in ipairs(list.columns) do
        local cell = cellAt(row, i)
        local x, width = sizes[i].x, sizes[i].width
        if i == 1 then x, width = x + indent + iconWidth, width - indent - iconWidth end
        cell:ClearAllPoints()
        -- Text over a bar sits a little higher, clear of it.
        cell:SetPoint("LEFT", row, "LEFT", 8 + x, item.bar and item.bar.column == i and 3 or 0)
        cell:SetWidth(math.max(1, width))
        cell:SetJustifyH(column.align or "LEFT")
        cell:SetText(item.cells and item.cells[i] or "")
        Skin:Text(cell, (item.roles and item.roles[i]) or (i == 1 and item.header and "accent") or "text")
        cell:Show()
    end
    for i = #list.columns + 1, #row.cells do row.cells[i]:Hide() end
    local bar = item.bar
    if bar and sizes[bar.column] then
        local size = sizes[bar.column]
        row.bar:ClearAllPoints()
        row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8 + size.x, 2)
        row.bar:SetWidth(size.width)
        row.bar.fill:SetWidth(math.max(px(1, row), size.width * math.max(0, math.min(1, bar.value))))
        row.bar:Show()
    else
        row.bar:Hide()
    end
end

function List:Row(index)
    local row = self.rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, self.body)
    row:SetHeight(self.rowHeight)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.stripe = fill(row, "text", 0)
    row.hover = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.hover:SetAllPoints(row)
    Skin:Texture(row.hover, "hover")
    row.hover:Hide()
    row.mark = row:CreateTexture(nil, "ARTWORK")
    row.mark:SetPoint("TOPLEFT")
    row.mark:SetPoint("BOTTOMLEFT")
    row.mark:SetWidth(px(2, row))
    Skin:Texture(row.mark, "accent")
    row.mark:Hide()
    row.list = self
    if self.spec.build then self.spec.build(row, self) else buildCells(row, self) end
    row:SetScript("OnEnter", function(button)
        button.hover:Show()
        local item = rawget(row, "item")
        if item and item.tooltip then
            GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
            item.tooltip(GameTooltip, item, button)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(button)
        button.hover:SetShown(row.item ~= nil and row.item.selected == true)
        if GameTooltip:GetOwner() == button then GameTooltip:Hide() end
    end)
    row:SetScript("OnClick", function(button, mouse)
        local item = rawget(row, "item")
        if item and item.onClick then item.onClick(item, mouse, button) end
    end)
    self.rows[index] = row
    return row
end

function List:Layout()
    self.widths = widths(self.columns, bodyWidth(self), self.need)
    self:LayoutHeader()
    self:Render()
end

function List:Render()
    if not self.widths then self.widths = widths(self.columns, bodyWidth(self), self.need) end
    local visible, items = self:Visible(), self.items
    self.offset = math.max(0, math.min(self:MaxOffset(), self.offset))
    local width = engine.SafeNumber(self.body:GetWidth(), 0) - BAR_W - 4
    for i = 1, visible + 1 do
        local item = items[self.offset + i]
        local row = (item or self.rows[i]) and self:Row(i)
        if row then
            if item and i <= visible then
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", self.body, "TOPLEFT", 0, -(i - 1) * self.rowHeight)
                row:SetWidth(width)
                row.item = item
                Skin:Texture(row.stripe, "text", (self.offset + i) % 2 == 0 and 0.025 or 0)
                row.mark:SetShown(item.selected == true)
                row.hover:SetShown(item.selected == true or row:IsMouseOver() == true)
                if self.spec.fill then self.spec.fill(row, item, self) else fillCells(row, item, self) end
                row:Show()
            else
                row.item = nil
                row:Hide()
            end
        end
    end
    for i = visible + 2, #self.rows do
        self.rows[i].item = nil
        self.rows[i]:Hide()
    end
    self.emptyText:SetShown(#items == 0)
    local max = self:MaxOffset()
    self.bar:SetShown(max > 0)
    if max > 0 then
        local height = engine.SafeNumber(self.bar:GetHeight(), 0)
        self.bar.thumb:SetHeight(math.max(20, height * visible / #items))
        self.syncing = true
        self.bar:SetMinMaxValues(0, max)
        self.bar:SetValue(self.offset)
        self.syncing = false
    end
end

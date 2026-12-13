-- Other addons' LibDataBroker feeds as optional readouts (PNL-06). Data
-- sources show their text; launchers show their name and are also listed in
-- the Addons menu. Which feeds show is saved per profile in db.feeds; the
-- list is a small window of its own (feeds appear at any time), opened from
-- the settings or with /auro panel feeds.
local _, panel = ...
local engine = AuroEngine
local UI, Skin = engine.UI, engine.Skin
local SafeString, SafeNumber, IsSecret = engine.SafeString, engine.SafeNumber, engine.IsSecret

local listener, feeds = {}, {}
panel.feeds = feeds

local TYPES = { ["data source"] = true, launcher = true }
local WATCHED = { text = true, value = true, suffix = true, label = true, type = true }

local function label(obj, name)
    return SafeString(obj.label) or name
end

local function text(obj, name)
    if obj.type == "launcher" then return label(obj, name) end
    local raw = obj.text
    local shown = SafeString(raw)
    if SafeNumber(raw) then shown = tostring(raw) end
    if shown then return shown end
    local value = obj.value
    if not IsSecret(value) and (type(value) == "number" or type(value) == "string") then
        local suffix = SafeString(obj.suffix, "")
        return tostring(value) .. (suffix ~= "" and (" " .. suffix) or "")
    end
    return "-"
end

local function enter(obj, widget)
    local tooltip = not IsSecret(obj.tooltip) and obj.tooltip or nil
    if type(tooltip) == "table" and type(tooltip.Show) == "function" then
        widget.feedTooltip = tooltip
        if tooltip.SetOwner then
            tooltip:SetOwner(widget, panel:TooltipAnchor())
        else
            tooltip:ClearAllPoints()
            local top = panel:Edge() == "TOP"
            tooltip:SetPoint(top and "TOP" or "BOTTOM", widget, top and "BOTTOM" or "TOP", 0, 0)
        end
        tooltip:Show()
    elseif type(obj.OnEnter) == "function" then
        widget.feedEntered = true
        panel.CallOther(obj.OnEnter, widget)
    elseif type(obj.OnTooltipShow) == "function" then
        GameTooltip:SetOwner(widget, panel:TooltipAnchor())
        GameTooltip:ClearLines()
        if panel.CallOther(obj.OnTooltipShow, GameTooltip) then GameTooltip:Show() end
    elseif SafeString(obj.tooltiptext) then
        GameTooltip:SetOwner(widget, panel:TooltipAnchor())
        GameTooltip:SetText(obj.tooltiptext)
        GameTooltip:Show()
    end
end

local function leave(obj, widget)
    local tooltip = widget.feedTooltip
    if tooltip then
        widget.feedTooltip = nil
        if not tooltip.GetOwner or tooltip:GetOwner() == widget then tooltip:Hide() end
    end
    if widget.feedEntered then
        widget.feedEntered = nil
        panel.CallOther(obj.OnLeave, widget)
    end
end

local function add(name, obj)
    if IsSecret(name) or type(name) ~= "string" or feeds[name] or type(obj) ~= "table"
        or IsSecret(obj.type) or not TYPES[obj.type] then return end
    -- AuroUI's own launcher is in the Addons menu through the compartment.
    if engine.Launcher and name == engine.Launcher.name then return end
    local spec = {
        id = "feed:" .. name, feed = name, obj = obj, label = label(obj, name), bare = obj.type == "launcher",
        desc = "A data feed from another addon (LibDataBroker).",
        supported = function() return not IsSecret(obj.type) and TYPES[obj.type] == true end,
        get = function() return text(obj, name) end,
        enter = function(widget) enter(obj, widget) end,
        leave = function(widget) leave(obj, widget) end,
        click = function(widget, button) panel.CallOther(obj.OnClick, widget, button) end,
    }
    spec.rightClick = spec.click
    feeds[name] = spec
    panel:AddReadout(spec)
    if obj.type == "launcher" then panel:RefreshAddons() end
    panel:RefreshFeedWindow()
end

local function changed(name, key, obj)
    local spec = feeds[name]
    if not spec then return add(name, obj) end
    if not WATCHED[key] then return end
    if key == "label" then
        spec.label = label(spec.obj, name)
        panel:RefreshFeedWindow()
    elseif key == "type" then
        spec.bare = not IsSecret(spec.obj.type) and spec.obj.type == "launcher"
        panel:Layout()
    end
    panel:Refresh(spec.id)
end

-- The library may arrive with a later addon: safe to call again.
function panel:HookBroker()
    if self.broker then return true end
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    if not ldb then return false end
    self.broker = ldb
    ldb.RegisterCallback(listener, "LibDataBroker_DataObjectCreated", function(_, name, obj) add(name, obj) end)
    ldb.RegisterCallback(listener, "LibDataBroker_AttributeChanged", function(_, name, key, _, obj)
        changed(name, key, obj)
    end)
    for name, obj in ldb:DataObjectIterator() do add(name, obj) end
    return true
end

function panel.FeedNames()
    local names = {}
    for name in pairs(feeds) do names[#names + 1] = name end
    table.sort(names, function(a, b)
        local left, right = feeds[a].label:lower(), feeds[b].label:lower()
        return left < right or (left == right and a < b)
    end)
    return names
end

function panel:SetFeedShown(name, shown)
    if not (self.db and feeds[name]) then return false end
    self.db.feeds[name] = shown and true or nil
    self:Layout()
    self:Refresh(feeds[name].id)
    return true
end

-- The window ------------------------------------------------------------------------------------

local WIDTH, HEIGHT, ROW = 360, 380, 26
local window

local function ensureWindow()
    if window then return window end
    window = UI.Window("AuroPanelFeeds", WIDTH, HEIGHT, "AuroPanel data feeds")
    engine.Appearance:SetOwner(window, "AuroPanel")
    window.note = UI.Text(window, "Other addons' LibDataBroker feeds. Ticked feeds show on the panel; "
        .. "launchers are also in the Addons menu.", "label", "muted")
    window.note:SetPoint("TOPLEFT", 16, -40)
    window.note:SetPoint("RIGHT", -16, 0)
    window.note:SetWordWrap(true)
    window.area = UI.ScrollArea(window)
    window.area:SetPoint("TOPLEFT", 16, -80)
    window.area:SetPoint("BOTTOMRIGHT", -16, 16)
    window.empty = UI.Text(window.area.content, "No data feeds yet. Addons that publish LibDataBroker feeds, "
        .. "including most addons with minimap buttons, are listed here.", "label", "muted")
    window.empty:SetPoint("TOPLEFT")
    window.empty:SetPoint("RIGHT")
    window.empty:SetWordWrap(true)
    window.rows = {}
    window:SetScript("OnShow", function() panel:RefreshFeedWindow() end)
    return window
end

function panel:RefreshFeedWindow()
    if not (window and window:IsShown()) then return end
    local content, names = window.area.content, panel.FeedNames()
    for _, row in pairs(window.rows) do row:Hide() end
    for i, name in ipairs(names) do
        local row = window.rows[name]
        if not row then
            row = UI.Toggle(content, feeds[name].label,
                function() return panel.db and panel.db.feeds[name] == true end,
                function(value) panel:SetFeedShown(name, value) end)
            window.rows[name] = row
        end
        row.label:SetText(feeds[name].label)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW)
        row:SetPoint("RIGHT", content, "RIGHT", 0, 0)
        row:SetEnabled(panel.active == true)
        row:Refresh()
        row:Show()
    end
    window.empty:SetShown(#names == 0)
    content:SetHeight(math.max(1, #names * ROW))
    window.area:Update()
end

function panel:ToggleFeedWindow()
    ensureWindow()
    window:SetShown(not window:IsShown())
end

function panel:HideFeedWindow()
    if window then window:Hide() end
end

Skin:OnChange(function() panel:RefreshFeedWindow() end)

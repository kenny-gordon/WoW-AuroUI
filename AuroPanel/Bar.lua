-- The panel: a full-width flat bar on the top or bottom screen edge with a
-- row of readouts (PNL-01, PNL-02), their tooltips and clicks (PNL-04), the
-- once-a-second tick, the reserved space (PNL-07) and the shared values
-- (PNL-09).
--
-- AuroPanel is AuroUI's own frame, not a secure module: it updates in combat.
-- Only its inset waits for combat, since the inset moves protected frames.
local addonName, panel = ...
local engine = AuroEngine
local UI, Skin, Media, Pixel = engine.UI, engine.Skin, engine.Media, engine.Pixel
local SafeString = engine.SafeString

panel.widgets, panel.errors = {}, {}

-- Blizzard frames nobody places that move with the inset (ENG-71). Chat
-- frames are not moved: the client and chat addons save and dock them.
panel.FOLLOWERS = { "MinimapCluster", "BuffFrame", "DebuffFrame", "ObjectiveTrackerFrame",
    "UIWidgetTopCenterContainerFrame" }

local function colors() return Skin:GetColors(addonName) end

local function hex(color)
    local function byte(v) return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5) end
    return string.format("%02x%02x%02x", byte(color[1]), byte(color[2]), byte(color[3]))
end

function panel:Edge()
    return self.db and self.db.edge == "BOTTOM" and "BOTTOM" or "TOP"
end

function panel:TooltipAnchor()
    return self:Edge() == "TOP" and "ANCHOR_BOTTOM" or "ANCHOR_TOP"
end

-- Readouts --------------------------------------------------------------------------------------

function panel:Report(spec, phase, failure)
    local key = spec.id .. ":" .. phase
    if self.errors[key] then return end
    self.errors[key] = true
    self.handle:Log("warn", "readout." .. spec.id, spec.label .. " (" .. phase .. "): "
        .. SafeString(failure, "restricted error") .. ".")
end

function panel:Run(spec, phase, fn, ...)
    local ok, failure = pcall(fn, ...)
    if not ok then self:Report(spec, phase, failure) end
    return ok
end

function panel:Supported(spec)
    if not spec.supported then return true end
    local ok, result = pcall(spec.supported)
    return ok and result == true
end

-- Whether the player chose it (or another module asked for it) and it applies here.
function panel:Wanted(spec)
    if not self.db then return false end
    local on
    if spec.feed then on = self.db.feeds[spec.feed] == true else on = self.db.show[spec.id] == true end
    if not on and spec.requested then on = spec.requested() == true end
    return on and self:Supported(spec)
end

function panel:Shown(spec)
    return self.active == true and self:Wanted(spec)
end

function panel.ReadoutById(id)
    for _, spec in ipairs(panel.readouts) do
        if spec.id == id then return spec end
    end
end

local function valueColor(color)
    if color then return color end
    local mode = panel.db.valueColor
    if mode == "class" then
        local _, class = UnitClass("player")
        local classColor = RAID_CLASS_COLORS and RAID_CLASS_COLORS[SafeString(class, "")]
        if classColor then return { classColor.r, classColor.g, classColor.b } end
    elseif mode == "accent" then
        return colors().accent
    end
end

-- The plain text of a readout, without color codes (tests and /auro probe).
function panel:Plain(id)
    local widget = self.widgets[id]
    return widget and panel.StripCodes(widget.text:GetText() or "") or ""
end

function panel:ShowTooltip(widget, spec, refreshing)
    if spec.onEnter and not refreshing then self:Run(spec, "request", spec.onEnter) end
    local accent, muted = colors().accent, colors().muted
    GameTooltip:SetOwner(widget, self:TooltipAnchor())
    GameTooltip:SetText(spec.label, accent[1], accent[2], accent[3])
    if spec.desc then GameTooltip:AddLine(spec.desc, 0.8, 0.8, 0.8, true) end
    if spec.tooltip then
        local function add(left, right, color)
            local r, g, b = 1, 1, 1
            if color then r, g, b = color[1], color[2], color[3] end
            if right then
                GameTooltip:AddDoubleLine(left, right, 0.8, 0.8, 0.8, r, g, b)
            else
                GameTooltip:AddLine(left, r, g, b, true)
            end
        end
        GameTooltip:AddLine(" ")
        if not self:Run(spec, "tooltip", spec.tooltip, add) then
            GameTooltip:AddLine("Details unavailable.", muted[1], muted[2], muted[3])
        end
    end
    if spec.hint then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(spec.hint, muted[1], muted[2], muted[3])
    end
    GameTooltip:Show()
end

-- Redraws one readout (id), the periodic ones, or all.
function panel:Refresh(id, periodicOnly)
    if not (self.frame and self.frame:IsShown()) then return end
    local changed = false
    local muted = colors().muted
    for _, spec in ipairs(self.readouts) do
        local widget = self.widgets[spec.id]
        if widget and widget:IsShown() and (not id or id == spec.id) and (not periodicOnly or spec.periodic) then
            local ok, text, color = pcall(spec.get)
            if ok then
                text = SafeString(text)
                if not text then ok, text = false, "the readout gave no readable text" end
            end
            if not ok then
                self:Report(spec, "value", text)
                text, color = "Unavailable", nil
            end
            color = valueColor(type(color) == "table" and color or nil)
            local value = color and ("|cff" .. hex(color) .. text .. "|r") or text
            local label = (self.db.labels and not spec.bare) and ("|cff" .. hex(muted) .. spec.label .. ":|r ") or ""
            local rendered = label .. value
            if widget.text:GetText() ~= rendered then
                widget.text:SetText(rendered)
                changed = true
            end
            if self.hovered == spec and not spec.enter and GameTooltip:GetOwner() == widget then
                self:ShowTooltip(widget, spec, true)
            end
        end
    end
    if changed and self.db.sizing == "content" then self:LayoutReadouts() end
end

-- Widgets ---------------------------------------------------------------------------------------

local function createWidget(spec)
    local widget = CreateFrame("Button", nil, panel.frame)
    widget.text = UI.Text(widget, "", panel.db and panel.db.fontSize or 12)
    widget.text:SetPoint("LEFT", widget, "LEFT", 8, 0)
    widget.text:SetPoint("RIGHT", widget, "RIGHT", -8, 0)
    widget.text:SetWordWrap(false)
    widget.text:SetJustifyH("CENTER")
    widget:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function left() widget:GetScript("OnLeave")(widget) end
    widget:SetScript("OnEnter", function(self)
        panel.hovered = spec
        if spec.enter then panel:Run(spec, "enter", spec.enter, self) else panel:ShowTooltip(self, spec) end
        if spec.opens then panel.Opener:Arm(self, spec.opens, left) end
    end)
    widget:SetScript("OnLeave", function(self)
        if panel.Opener:Covers(self) then return end
        if panel.hovered == spec then panel.hovered = nil end
        if spec.leave then panel:Run(spec, "leave", spec.leave, self) end
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    widget:SetScript("OnHide", function(self)
        if panel.Opener:Covers(self) then panel.Opener:Disarm() end
        if panel.hovered == spec then self:GetScript("OnLeave")(self) end
    end)
    widget:SetScript("OnClick", function(self, button)
        if spec.opens then return panel.Opener.Refuse() end
        local action = button == "RightButton" and spec.rightClick or spec.click
        if action then panel:Run(spec, "click", action, self, button) end
    end)
    widget:Hide()
    panel.widgets[spec.id] = widget
    return widget
end

-- A readout added after load (another addon's data feed).
function panel:AddReadout(spec)
    self.readouts[#self.readouts + 1] = spec
    if not self.frame then return end
    createWidget(spec)
    if self:Shown(spec) then self:Layout() end
end

-- Lays the shown readouts out side by side: equal widths, or content widths
-- where short readouts keep their natural width and long ones share the rest.
function panel:LayoutReadouts()
    local db, list = self.db, {}
    for _, spec in ipairs(self.readouts) do
        local widget = self.widgets[spec.id]
        local shown = self:Shown(spec)
        widget:SetShown(shown)
        if shown then
            Media:SetFont(widget.text, db.fontSize)
            list[#list + 1] = spec
        end
    end
    if #list == 0 then return end
    local px = Pixel:Px(1, self.frame)
    local available = math.max(0, (self.frame:GetWidth() or 0) - 2 * px)
    local widths = {}
    if db.sizing == "content" then
        local remaining, pending = available, {}
        for _, spec in ipairs(list) do
            widths[spec.id] = self.widgets[spec.id].text:GetStringWidth() + 16
            pending[#pending + 1] = spec
        end
        local changed = true
        while changed and #pending > 0 do
            changed = false
            local share = remaining / #pending
            for i = #pending, 1, -1 do
                local spec = pending[i]
                if widths[spec.id] <= share then
                    remaining = remaining - widths[spec.id]
                    table.remove(pending, i)
                    changed = true
                end
            end
        end
        for _, spec in ipairs(pending) do widths[spec.id] = remaining / #pending end
    end
    local offset, equal = px, available / #list
    for _, spec in ipairs(list) do
        local widget, width = self.widgets[spec.id], widths[spec.id] or equal
        widget:ClearAllPoints()
        widget:SetPoint("TOPLEFT", self.frame, "TOPLEFT", offset, -px)
        widget:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", offset, px)
        widget:SetWidth(width)
        offset = offset + width
    end
    self.Opener:Follow()
end

-- Space and shared values -----------------------------------------------------------------------

-- The reserved strip: the panel, its strips and the gap. Kept while Edit Mode
-- hides the panel, so nothing jumps.
function panel:InsetSize()
    if not (self.active and self.db.reserveSpace) then return nil end
    return self.db.height + (self.stripHeight or 0) + self.db.edgePadding
end

function panel:ApplyInset()
    local edge, size = self:Edge(), self:InsetSize()
    local other = edge == "TOP" and "BOTTOM" or "TOP"
    self.handle:WhenSafe("inset", function()
        self.handle:SetInset(other, nil)
        self.handle:SetInset(edge, size)
    end)
end

function panel:Follow(on)
    self.handle:WhenSafe("follow", function()
        for _, name in ipairs(self.FOLLOWERS) do
            local frame = rawget(_G, name)
            if type(frame) == "table" then
                if on then self.handle:FollowInsets(frame) else self.handle:StopFollowingInsets(frame) end
            end
        end
    end)
end

-- Tells other modules what the panel shows: AuroMaps hides its own clock and
-- addon button while the panel duplicates them, AuroBars its micro menu and
-- bag bar while the panel hosts them.
function panel:PublishShared()
    local shown = self.frame and self.frame:IsShown()
    local clock, addons = self.ReadoutById("clock"), self.ReadoutById("addons")
    self.handle:Publish("panelClock", (shown and clock and self:Shown(clock)) and true or nil)
    self.handle:Publish("panelAddons", (shown and addons and self:Shown(addons)) and true or nil)
    self.handle:Publish("panelEdge", self.active and self:Edge() or nil)
    -- The micro menu and bags live here (Aurochs): Action Bars' step aside
    -- while the Menu and Bags readouts show. The panel never parks Blizzard's
    -- own: Action Bars already holds them, and parking them as well made
    -- Blizzard re-place the action bars in combat, where it was blocked.
    local menu, bags = self.ReadoutById("menu"), self.ReadoutById("bags")
    local hosting = shown and self:MenusInPanel() and menu and bags and self:Shown(menu) and self:Shown(bags)
    self.handle:Publish("panelMenus", hosting and true or nil)
end

-- The tick refreshes periodic readouts (performance, time) once a second,
-- and sleeps while none shows.
function panel:Schedule()
    local periodic = false
    if self.frame and self.frame:IsShown() then
        for _, spec in ipairs(self.readouts) do
            if spec.periodic and self:Shown(spec) then
                periodic = true
                break
            end
        end
    end
    if not periodic then return self.handle:StopTicker("tick") end
    self.handle:Ticker("tick", 1, function()
        panel:Refresh(nil, true)
        if not (panel.frame and panel.frame:IsShown()) then return false end
    end)
end

-- Layout ----------------------------------------------------------------------------------------

function panel:Layout()
    if not self.frame then return end
    local count = 0
    for _, spec in ipairs(self.readouts) do
        if self:Shown(spec) then count = count + 1 end
    end
    self.stripHeight = self.active and self:LayoutStrips() or 0
    local editMode = engine.EditMode:IsActive()
    self.frame:SetShown(self.active == true and (count > 0 or self.stripHeight > 0) and not editMode)
    if not self.frame:IsShown() then
        self:HideMenu()
        if not self.active then self:HideStrips() end
    end
    self:LayoutReadouts()
    self:ApplyInset()
    self:PublishShared()
    self:Schedule()
    self:Refresh()
end

local function place()
    local frame, top = panel.frame, panel:Edge() == "TOP"
    panel.placing = true
    frame:ClearAllPoints()
    frame:SetPoint(top and "TOPLEFT" or "BOTTOMLEFT", UIParent, top and "TOPLEFT" or "BOTTOMLEFT", 0, 0)
    frame:SetPoint(top and "TOPRIGHT" or "BOTTOMRIGHT", UIParent, top and "TOPRIGHT" or "BOTTOMRIGHT", 0, 0)
    frame:SetHeight(panel.db.height)
    panel.placing = nil
end

function panel:EnsureFrame()
    if self.frame then return self.frame end
    local frame = CreateFrame("Frame", "AuroPanelBar", UIParent)
    engine.Appearance:SetOwner(frame, addonName)
    frame:SetFrameStrata("LOW")
    frame:Hide()
    Skin:Flat(frame, "window", "border")
    frame:SetScript("OnHide", function()
        panel.Opener:Disarm()
        if panel.hovered then
            local widget = panel.widgets[panel.hovered.id]
            if widget then widget:GetScript("OnLeave")(widget) end
        end
    end)
    frame:SetScript("OnSizeChanged", function()
        if not panel.placing and panel.active then panel:LayoutReadouts() end
    end)
    self.frame = frame
    for _, spec in ipairs(self.readouts) do createWidget(spec) end
    return frame
end

-- shown: the module is on (onEnable and onDisable pass it).
function panel:Apply(shown)
    if not self.db then return end
    if shown == nil then shown = self.handle:IsEnabled() end
    self.active = shown and true or false
    if not self.active and not self.frame then return end
    self:EnsureFrame()
    place()
    if self.active then
        self:TrackGold()
        self:HookCompartment()
        self:HookBroker()
    else
        self:HideFeedWindow()
    end
    self:ReadStrips()
    self:Follow(self.active)
    self:Layout()
end

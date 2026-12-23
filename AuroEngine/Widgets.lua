-- AuroUI's flat controls, shared by the engine's windows and by modules
-- (bags, meter, alts): solid fills,
-- exact 1px borders, the AuroUI font, and the accent color to show state.
-- Hover shows the accent border, pressed controls sink to the panel color, and
-- disabled controls turn muted.
--
-- One size rule: every width and height is in the parent's UI units. Borders
-- are drawn by Skin:Flat and stay one physical pixel. Colors are skin roles.
local _, engine = ...

local UI = {}
engine.UI = UI

local Skin, Media = engine.Skin, engine.Media

-- Text ------------------------------------------------------------------------------

-- A font string in the AuroUI font. size is a type role or UI units.
function UI.Text(parent, text, size, role, layer)
    local label = parent:CreateFontString(nil, layer or "OVERLAY")
    Media:SetFont(label, size or "label")
    Skin:Text(label, role or "text")
    label:SetJustifyH("LEFT")
    if text then label:SetText(text) end
    return label
end

-- A hover tooltip through GameTooltip, so a tooltip addon's skin applies.
-- title and description may be functions.
function UI.Tooltip(frame, title, description)
    if not description or description == "" then return end
    function frame:ShowHint()
        local heading = type(title) == "function" and title() or title
        local detail = type(description) == "function" and description() or description
        if not detail or detail == "" then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local accent, text = Skin.colors.accent, Skin.colors.text
        GameTooltip:SetText(heading or "", accent[1], accent[2], accent[3])
        GameTooltip:AddLine(detail, text[1], text[2], text[3], true)
        GameTooltip:Show()
    end
    function frame:HideHint()
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end
    frame:HookScript("OnEnter", frame.ShowHint)
    frame:HookScript("OnLeave", frame.HideHint)
end

local function rule(parent)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(engine.Pixel:Px(1, parent))
    Skin:Texture(line, "line")
    return line
end

-- A section heading in the accent color with a rule underneath.
function UI.Header(parent, text)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetHeight(36)
    frame.label = UI.Text(frame, text, "heading", "accent")
    frame.label:SetPoint("BOTTOMLEFT", 0, 7)
    frame.rule = rule(frame)
    frame.rule:SetPoint("BOTTOMLEFT")
    frame.rule:SetPoint("BOTTOMRIGHT")
    return frame
end

-- Glyphs and buttons ----------------------------------------------------------------

-- A Material Symbols icon from Media/Icons, tinted by a role.
function UI.Glyph(parent, name, size, role, layer)
    local texture = parent:CreateTexture(nil, layer or "OVERLAY")
    texture:SetTexture(Media.ICON_PATH .. name .. ".tga")
    texture:SetSize(size or 14, size or 14)
    Skin:Vertex(texture, role or "text")
    return texture
end

local function restButton(button)
    if button.Refresh then button:Refresh() else Skin:Flat(button, "control", "border") end
end

function UI.Button(parent, text, width, height, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width or 120, height or 24)
    Skin:Flat(button, "control", "border")
    button.label = UI.Text(button, text, "label", "button")
    button.label:SetPoint("LEFT", 6, 0)
    button.label:SetPoint("RIGHT", -6, 0)
    button.label:SetJustifyH("CENTER")
    button.label:SetWordWrap(false)
    button.onClick = onClick
    function button:SetText(value) self.label:SetText(value) end
    function button:GetText() return self.label:GetText() end
    button:SetScript("OnEnter", function(self)
        if self:IsEnabled() then Skin:Flat(self, "hover", "accent") end
    end)
    button:SetScript("OnLeave", restButton)
    button:SetScript("OnMouseDown", function(self)
        if self:IsEnabled() then Skin:Flat(self, "panel", "accent") end
    end)
    button:SetScript("OnMouseUp", function(self)
        if not self:IsEnabled() then return end
        if self:IsMouseOver() then Skin:Flat(self, "hover", "accent") else restButton(self) end
    end)
    button:SetScript("OnEnable", function(self)
        Skin:Text(self.label, "button")
        restButton(self)
    end)
    button:SetScript("OnDisable", function(self)
        Skin:Text(self.label, "muted")
        Skin:Flat(self, "control", "border")
    end)
    button:SetScript("OnClick", function(self, mouseButton)
        if self:IsEnabled() and self.onClick then self.onClick(self, mouseButton) end
    end)
    return button
end

-- A square button showing a glyph; the glyph follows the button's state.
function UI.IconButton(parent, icon, size, onClick, iconSize)
    local button = UI.Button(parent, "", size or 24, size or 24, onClick)
    button.icon = UI.Glyph(button, icon, iconSize or math.floor((size or 24) * 0.65))
    button.icon:SetPoint("CENTER")
    button:HookScript("OnEnter", function(self)
        if self:IsEnabled() then Skin:Vertex(self.icon, "accent") end
    end)
    button:HookScript("OnLeave", function(self) Skin:Vertex(self.icon, self:IsEnabled() and "text" or "muted") end)
    button:HookScript("OnEnable", function(self) Skin:Vertex(self.icon, "text") end)
    button:HookScript("OnDisable", function(self) Skin:Vertex(self.icon, "muted") end)
    return button
end

function UI.CloseButton(parent, size, onClick)
    local button = UI.IconButton(parent, "close", size or 24, onClick or function() parent:Hide() end)
    UI.Tooltip(button, "Close", "Close this window. Escape also closes it.")
    return button
end

-- The title bar every AuroUI tool window shares (bags, bank, guild bank,
-- alts): AuroUI's bull icon, the title in the heading size and accent, and
-- one close button size. left and top place the icon (default 8, 6);
-- onClose defaults to hiding frame. Returns the title, close button and icon.
UI.TITLE_ICON, UI.TITLE_CLOSE = 16, 20
function UI.TitleBar(frame, text, options)
    options = options or {}
    local left, top = options.left or 8, options.top or 6
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(engine.Theme and engine.Theme.ICON or nil)
    icon:SetSize(UI.TITLE_ICON, UI.TITLE_ICON)
    icon:SetPoint("TOPLEFT", left, -top)
    local title = UI.Text(frame, text, "heading", "accent")
    title:SetPoint("LEFT", icon, "RIGHT", 5, 0)
    local close = UI.CloseButton(frame, UI.TITLE_CLOSE, options.onClose)
    close:SetPoint("TOPRIGHT", -4, -math.max(2, top - 2))
    return title, close, icon
end

-- A button for destructive actions: the first click arms it, a second click
-- within three seconds confirms.
UI.CONFIRM_SECONDS = 3
function UI.ConfirmButton(parent, text, width, height, onConfirm)
    local button = UI.Button(parent, text, width, height)
    button.idleText, button.onConfirm = text, onConfirm
    -- Rebinds a pooled button to another action; disarms it.
    function button:SetAction(label, action)
        self.idleText, self.onConfirm = label, action
        self:Disarm()
    end
    function button:Disarm()
        self.armed = nil
        self.label:SetText(self.idleText)
    end
    button:HookScript("OnHide", button.Disarm)
    button:HookScript("OnDisable", button.Disarm)
    button.onClick = function(self)
        if self.armed then
            self:Disarm()
            if self.onConfirm then self.onConfirm(self) end
            return
        end
        local token = {}
        self.armed = token
        self.label:SetText("Click again to confirm")
        if C_Timer and C_Timer.After then
            C_Timer.After(UI.CONFIRM_SECONDS, function()
                if self.armed == token then self:Disarm() end
            end)
        end
    end
    return button
end

-- A flat resize grip in the bottom-right corner.
function UI.ResizeGrip(frame, onDone)
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip.dots = {}
    local dot, gap = engine.Pixel:Px(2, frame), engine.Pixel:Px(4, frame)
    for row = 0, 2 do
        for column = 0, row do
            local texture = grip:CreateTexture(nil, "ARTWORK")
            texture:SetSize(dot, dot)
            texture:SetPoint("BOTTOMRIGHT", -column * gap, (2 - row) * gap)
            Skin:Texture(texture, "muted")
            grip.dots[#grip.dots + 1] = texture
        end
    end
    local function paint(role) for _, texture in ipairs(grip.dots) do Skin:Texture(texture, role) end end
    grip:SetScript("OnEnter", function() paint("accent") end)
    grip:SetScript("OnLeave", function() if not grip.sizing then paint("muted") end end)
    grip:SetScript("OnMouseDown", function()
        grip.sizing = true
        frame:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function()
        grip.sizing = nil
        frame:StopMovingOrSizing()
        if not grip:IsMouseOver() then paint("muted") end
        if onDone then onDone() end
    end)
    return grip
end

-- Choices ---------------------------------------------------------------------------
-- A select shows the current choice between < and > arrows, which step to the
-- previous or next choice and stop at either end; clicking the value opens the
-- whole list. choices is a list of { value, label } or a function returning one.

local LIST_ROWS, LIST_ROW_HEIGHT = 12, 22
local choiceList

local function indexOf(list, value)
    for i, choice in ipairs(list) do
        if choice.value == value then return i end
    end
end

function UI.CloseChoices()
    if choiceList and choiceList:IsShown() then choiceList:Hide() end
end

local function renderChoices()
    local list, owner = choiceList.list, choiceList.owner
    local shown = math.min(#list, LIST_ROWS)
    choiceList.offset = math.max(0, math.min(choiceList.offset, #list - shown))
    local width = owner:GetWidth()
    choiceList.box:SetSize(width, LIST_ROW_HEIGHT * shown + 2)
    local current = owner.getValue()
    for i = 1, math.max(shown, #choiceList.rows) do
        local row = choiceList.rows[i]
        if i <= shown and not row then
            row = UI.Button(choiceList.box, "", width - 2, LIST_ROW_HEIGHT)
            row.label:SetJustifyH("LEFT")
            row:SetPoint("TOPLEFT", 1, -1 - LIST_ROW_HEIGHT * (i - 1))
            row.onClick = function(self)
                local target = choiceList.owner
                UI.CloseChoices()
                if target and self.choice then target:Choose(self.choice.value) end
            end
            choiceList.rows[i] = row
        end
        if row then
            local choice = i <= shown and list[i + choiceList.offset] or nil
            row.choice = choice
            if choice then
                row:SetWidth(width - 2)
                row.label:SetText(choice.label)
                local selected = choice.value == current
                Skin:Text(row.label, selected and "accent" or "text")
                row.Refresh = function(self) Skin:Flat(self, selected and "hover" or "control", selected and "accent" or "control") end
                row:Refresh()
                row:Show()
            else
                row:Hide()
            end
        end
    end
end

local function openChoices(owner, list)
    if not choiceList then
        -- A full-screen catcher closes the list on any click outside it.
        choiceList = CreateFrame("Button", nil, UIParent)
        choiceList:SetAllPoints(UIParent)
        choiceList:SetFrameStrata("FULLSCREEN_DIALOG")
        choiceList:EnableMouse(true)
        choiceList:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        choiceList:SetScript("OnClick", UI.CloseChoices)
        choiceList:SetScript("OnHide", function(self) self.owner, self.list = nil, nil end)
        choiceList.box = CreateFrame("Frame", nil, choiceList)
        choiceList.box:SetClampedToScreen(true)
        choiceList.box:EnableMouse(true)
        choiceList.box:EnableMouseWheel(true)
        choiceList.box:SetScript("OnMouseWheel", function(_, delta)
            choiceList.offset = choiceList.offset - delta
            renderChoices()
        end)
        Skin:Flat(choiceList.box, "panel", "accent")
        Skin:Shadow(choiceList.box)
        choiceList.rows = {}
        choiceList:Hide()
        UI.choiceList = choiceList
    end
    choiceList.owner, choiceList.list = owner, list
    choiceList.offset = math.max(0, (indexOf(list, owner.getValue()) or 1) - LIST_ROWS)
    choiceList.box:ClearAllPoints()
    choiceList.box:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    choiceList:Show()
    renderChoices()
end

local function arrow(owner, icon, point, delta)
    local button = CreateFrame("Button", nil, owner)
    button:SetSize(18, owner:GetHeight())
    button:SetPoint(point)
    button.icon = UI.Glyph(button, icon, 14, "muted")
    button.icon:SetPoint("CENTER")
    button:SetScript("OnClick", function(self)
        if self:IsEnabled() then owner:Step(delta) end
    end)
    -- Keep the select's hover border and tooltip while over an arrow.
    button:SetScript("OnEnter", function(self)
        local enter = owner:GetScript("OnEnter")
        if enter then enter(owner) end
        if self:IsEnabled() then Skin:Vertex(self.icon, "accent") end
    end)
    button:SetScript("OnLeave", function(self)
        local leave = owner:GetScript("OnLeave")
        if leave then leave(owner) end
        Skin:Vertex(self.icon, self:IsEnabled() and "text" or "muted")
    end)
    return button
end

function UI.Cycle(parent, width, height, choices, get, set)
    local function list()
        local result = type(choices) == "function" and choices() or choices
        return type(result) == "table" and result or {}
    end
    local button = UI.Button(parent, "", width, height)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", 18, 0)
    button.label:SetPoint("RIGHT", -18, 0)
    button.getValue = get
    button.previous = arrow(button, "chevron_left", "LEFT", -1)
    button.next = arrow(button, "chevron_right", "RIGHT", 1)
    local function setArrow(control, enabled)
        control:SetEnabled(enabled)
        Skin:Vertex(control.icon, enabled and "text" or "muted")
    end
    function button:Refresh()
        local entries = list()
        local usable = #entries > 0 and not self.optionDisabled
        self:SetEnabled(usable)
        local i = indexOf(entries, get())
        self.label:SetText(#entries == 0 and "No choices available"
            or (i and entries[i].label or tostring(get() or "")))
        setArrow(self.previous, usable and i ~= 1)
        setArrow(self.next, usable and i ~= #entries)
        Skin:Flat(self, "control", "border")
        if choiceList and choiceList.owner == self and choiceList:IsShown() then
            if usable then choiceList.list = entries; renderChoices() else UI.CloseChoices() end
        end
    end
    function button:Choose(value)
        if not self:IsEnabled() then return end
        if value ~= get() then set(value) end
        self:Refresh()
    end
    -- An unknown saved value steps to the first entry going forward, or the
    -- last going back.
    function button:Step(delta)
        if not self:IsEnabled() then return end
        local entries = list()
        if #entries == 0 then self:Refresh(); return end
        local i = indexOf(entries, get()) or (delta > 0 and 0 or #entries + 1)
        local target = entries[i + delta]
        if target then set(target.value) end
        self:Refresh()
    end
    button.onClick = function(self, mouseButton)
        local entries = list()
        if #entries == 0 then self:Refresh(); return end
        if choiceList and choiceList.owner == self and choiceList:IsShown() then
            UI.CloseChoices()
        elseif mouseButton ~= "RightButton" then
            openChoices(self, entries)
        end
    end
    button:HookScript("OnHide", function(self)
        if choiceList and choiceList.owner == self then UI.CloseChoices() end
    end)
    button:Refresh()
    return button
end

-- Setting controls ------------------------------------------------------------------
-- Each returns a frame with :Refresh() (re-read the value) and
-- :SetEnabled(on). They size their own height; callers set the width.

-- A checkbox with its label; the whole row is clickable.
function UI.Toggle(parent, label, get, set)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(24)
    local box = CreateFrame("Frame", nil, row)
    box:SetSize(14, 14)
    box:SetPoint("LEFT")
    Skin:Flat(box, "control", "border")
    local mark = box:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT", 3, -3)
    mark:SetPoint("BOTTOMRIGHT", -3, 3)
    Skin:Texture(mark, "accent")
    row.box, row.mark = box, mark
    row.label = UI.Text(row, label, "label")
    row.label:SetPoint("LEFT", box, "RIGHT", 8, 0)
    row.label:SetPoint("RIGHT")
    function row:Refresh()
        local enabled = self:IsEnabled()
        mark:SetShown(get() and true or false)
        Skin:Text(self.label, enabled and "text" or "muted")
        Skin:Texture(mark, enabled and "accent" or "muted")
    end
    row:SetScript("OnClick", function(self)
        if not self:IsEnabled() then return end
        set(not get())
        self:Refresh()
    end)
    row:SetScript("OnEnter", function(self)
        if self:IsEnabled() then Skin:Flat(box, "hover", "accent") end
    end)
    row:SetScript("OnLeave", function() Skin:Flat(box, "control", "border") end)
    row:SetScript("OnEnable", function(self) self:Refresh() end)
    row:SetScript("OnDisable", function(self)
        Skin:Flat(box, "control", "border")
        self:Refresh()
    end)
    row:Refresh()
    return row
end

-- A label and value above a flat track with an accent fill and thumb. Values
-- snap to step; format(value) formats the shown value.
function UI.Slider(parent, label, minimum, maximum, step, get, set, format)
    local row = CreateFrame("Frame", nil, parent)
    row.minimum, row.maximum, row.step, row.format = minimum, maximum, step or 1, format
    row:SetHeight(42)
    row.value = UI.Text(row, "", "label", "accent")
    row.value:SetPoint("TOPRIGHT")
    row.value:SetJustifyH("RIGHT")
    row.label = UI.Text(row, label, "label")
    row.label:SetPoint("TOPLEFT")
    row.label:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
    row.label:SetWordWrap(false)
    local track = CreateFrame("Frame", nil, row)
    track:SetPoint("BOTTOMLEFT", 0, 5)
    track:SetPoint("BOTTOMRIGHT", 0, 5)
    track:SetHeight(6)
    Skin:Flat(track, "control", "border")
    local slider = CreateFrame("Slider", nil, row)
    slider:SetOrientation("HORIZONTAL")
    slider:SetPoint("LEFT", track, "LEFT")
    slider:SetPoint("RIGHT", track, "RIGHT")
    slider:SetHeight(16)
    slider:SetFrameLevel(track:GetFrameLevel() + 1)
    slider:EnableMouse(true)
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(8, 14)
    Skin:Texture(thumb, "accent")
    slider:SetThumbTexture(thumb)
    local fill = track:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("LEFT", track, "LEFT", engine.Pixel:Px(1, track), 0)
    fill:SetPoint("RIGHT", thumb, "CENTER")
    fill:SetHeight(4)
    Skin:Texture(fill, "accent", 0.5)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    local function snap(value)
        local low, high, size = row.minimum, row.maximum, row.step
        value = low + math.floor((value - low) / size + 0.5) * size
        value = tonumber(string.format("%.4f", math.max(low, math.min(high, value))))
        if value % 1 == 0 then value = math.floor(value) end
        return value
    end
    local function show(value)
        if row.format then
            row.value:SetText(row.format(value))
        elseif value % 1 == 0 then
            row.value:SetText(tostring(value))
        else
            row.value:SetText((string.format("%.2f", value):gsub("0+$", "")))
        end
    end
    slider:SetScript("OnValueChanged", function(_, value)
        value = snap(value)
        show(value)
        if row.syncing or row.optionDisabled then return end
        if value ~= get() then set(value) end
    end)
    slider:SetScript("OnEnter", function() Skin:Flat(track, "control", "accent") end)
    slider:SetScript("OnLeave", function() Skin:Flat(track, "control", "border") end)
    row.slider = slider
    -- Rebinds a pooled slider to another range.
    function row:SetRange(low, high, size, formatter)
        self.minimum, self.maximum, self.step, self.format = low, high, size or 1, formatter
        self.syncing = true
        slider:SetMinMaxValues(low, high)
        slider:SetValueStep(self.step)
        self.syncing = false
    end
    function row:Refresh()
        local value = tonumber(get()) or self.minimum
        self.syncing = true
        slider:SetValue(value)
        self.syncing = false
        show(value)
    end
    function row:SetEnabled(enabled)
        self.optionDisabled = not enabled
        slider:SetEnabled(enabled)
        Skin:Text(self.label, enabled and "text" or "muted")
        Skin:Text(self.value, enabled and "accent" or "muted")
        Skin:Texture(thumb, enabled and "accent" or "muted")
        Skin:Texture(fill, enabled and "accent" or "muted", 0.5)
    end
    row:SetRange(minimum, maximum, step, format)
    row:Refresh()
    return row
end

-- A label above a select.
function UI.Select(parent, label, choices, get, set)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(46)
    row.label = UI.Text(row, label, "label")
    row.label:SetPoint("TOPLEFT")
    row.button = UI.Cycle(row, 240, 24, choices, get, set)
    row.button:SetPoint("BOTTOMLEFT")
    function row:Refresh() self.button:Refresh() end
    function row:SetEnabled(enabled)
        self.button.optionDisabled = not enabled
        self.button:Refresh()
        Skin:Text(self.label, enabled and "text" or "muted")
    end
    return row
end

-- Text entry ------------------------------------------------------------------------

-- A one-line edit box with an optional placeholder.
function UI.EditBox(parent, width, height, placeholder)
    local edit = CreateFrame("EditBox", nil, parent)
    edit:SetSize(width or 160, height or 22)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(255)
    edit:SetTextInsets(6, 6, 0, 0)
    Media:SetFont(edit, "label")
    Skin:Text(edit, "text")
    Skin:Flat(edit, "control", "border")
    if placeholder then
        edit.placeholder = UI.Text(edit, placeholder, "label", "muted")
        edit.placeholder:SetPoint("LEFT", 6, 0)
        edit.placeholder:SetPoint("RIGHT", -6, 0)
        edit.placeholder:SetWordWrap(false)
    end
    function edit:UpdatePlaceholder()
        if self.placeholder then self.placeholder:SetShown(self:GetText() == "" and not self:HasFocus()) end
    end
    edit:SetScript("OnEscapePressed", edit.ClearFocus)
    edit:SetScript("OnEditFocusGained", function(self)
        Skin:Flat(self, "control", "accent")
        self:UpdatePlaceholder()
    end)
    edit:SetScript("OnEditFocusLost", function(self)
        Skin:Flat(self, "control", "border")
        self:UpdatePlaceholder()
    end)
    edit:SetScript("OnTextChanged", edit.UpdatePlaceholder)
    edit:UpdatePlaceholder()
    return edit
end

-- An edit box with a leading magnifier that lights up while focused.
function UI.SearchBox(parent, width, height, placeholder)
    local edit = UI.EditBox(parent, width, height, placeholder)
    local size = math.min(14, (height or 22) - 6)
    edit.icon = UI.Glyph(edit, "search", size, "muted")
    edit.icon:SetPoint("LEFT", 5, 0)
    local inset = 5 + size + 4
    edit:SetTextInsets(inset, 6, 0, 0)
    if edit.placeholder then edit.placeholder:SetPoint("LEFT", inset, 0) end
    edit:HookScript("OnEditFocusGained", function(self) Skin:Vertex(self.icon, "accent") end)
    edit:HookScript("OnEditFocusLost", function(self) Skin:Vertex(self.icon, "muted") end)
    return edit
end

-- Scrolling -------------------------------------------------------------------------
-- A scroll area with a thin flat scroll bar that appears only when needed.
-- area.content is the child to fill; set its height, then call area:Update().

local SCROLLBAR_WIDTH = 6
-- child: a frame to scroll instead of a new one, such as a multi-line edit box
-- (which sets its own height); it always leaves room for the bar.
function UI.ScrollArea(parent, child)
    local area = CreateFrame("ScrollFrame", nil, parent)
    local content = child or CreateFrame("Frame", nil, area)
    if not child then content:SetSize(1, 1) end
    area:SetScrollChild(content)
    area.content = content
    local bar = CreateFrame("Slider", nil, area)
    bar:SetOrientation("VERTICAL")
    bar:SetPoint("TOPRIGHT", area, "TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", 0, 0)
    bar:SetWidth(SCROLLBAR_WIDTH)
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    Skin:Flat(bar, "control", "control")
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(SCROLLBAR_WIDTH, 40)
    Skin:Texture(thumb, "muted")
    bar:SetThumbTexture(thumb)
    bar:SetScript("OnValueChanged", function(_, value)
        if area.syncing then return end
        area:SetVerticalScroll(value)
    end)
    bar:SetScript("OnEnter", function() Skin:Texture(thumb, "accent") end)
    bar:SetScript("OnLeave", function() Skin:Texture(thumb, "muted") end)
    area.bar = bar
    area:EnableMouseWheel(true)
    area:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetRange()
        self:Scroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * 40)))
    end)
    -- The content is as wide as the area, less the bar when it shows.
    function area:Width()
        return math.max(1, (self:GetWidth() or 1) - ((child or bar:IsShown()) and SCROLLBAR_WIDTH + 6 or 0))
    end
    function area:GetRange()
        local range = (content:GetHeight() or 0) - (self:GetHeight() or 0)
        -- Sizes round a little: content that fits must not get a bar.
        return range >= 1 and range or 0
    end
    function area:Scroll(value)
        self:SetVerticalScroll(value)
        self.syncing = true
        bar:SetValue(value)
        self.syncing = false
    end
    function area:Update()
        local range = self:GetRange()
        bar:SetShown(range > 0)
        bar:SetMinMaxValues(0, range)
        local height = self:GetHeight() or 1
        thumb:SetHeight(math.max(24, height * height / math.max(height, (content:GetHeight() or height))))
        content:SetWidth(self:Width())
        if self:GetVerticalScroll() > range then self:Scroll(range) end
    end
    area:SetScript("OnSizeChanged", function(self) self:Update() end)
    return area
end

-- The client doesn't draw a multi-line edit box that holds a lot of text (tens
-- of thousands of characters), though the text is there. So longer text is
-- shown in parts of about this many characters.
UI.COPY_PART = 4000

-- Splits text at line ends into parts that the client draws.
local function splitText(text)
    local parts, from = {}, 1
    while #text - from + 1 > UI.COPY_PART do
        local stop = from + UI.COPY_PART - 1
        local line = text:sub(from, stop):match(".*()\n")
        if line then stop = from + line - 1 end
        -- Never inside a UTF-8 character.
        while not line and stop > from and (text:byte(stop + 1) or 0) >= 128 and text:byte(stop + 1) < 192 do
            stop = stop - 1
        end
        parts[#parts + 1] = text:sub(from, stop)
        from = stop + 1
    end
    parts[#parts + 1] = text:sub(from)
    return parts
end

-- Lines of text to read and copy: scrolls, and turns pages when the text is
-- long. Typing puts the text back. panel.edit is the edit box.
function UI.CopyText(parent, size)
    local panel = CreateFrame("Frame", nil, parent)
    local edit = CreateFrame("EditBox", nil, panel)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(0)
    -- The font object brings Blizzard's text alignment; Media then sets the font.
    if ChatFontNormal then edit:SetFontObject(ChatFontNormal) end
    Media:SetFont(edit, size or "body")
    Skin:Text(edit, "text")
    -- The edit box itself is the scroll child: its height follows its text.
    local area = UI.ScrollArea(panel, edit)
    area:SetPoint("TOPLEFT")
    area:SetPoint("BOTTOMRIGHT")
    panel.edit, panel.area, panel.parts, panel.part = edit, area, { "" }, 1

    local function refresh()
        area:Update()
        if panel.toEnd then area:Scroll(area:GetRange()) end
    end
    edit:SetScript("OnTextChanged", function(self, typed)
        local text = panel.parts[panel.part]
        if typed and self:GetText() ~= text then self:SetText(text) end
        refresh()
    end)
    edit:SetScript("OnSizeChanged", refresh)
    panel:EnableMouse(true)
    panel:SetScript("OnMouseDown", function() edit:SetFocus() end)

    panel.previous = UI.Button(panel, "Previous", 90, 22, function() panel:ShowPart(panel.part - 1) end)
    panel.previous:SetPoint("BOTTOMLEFT")
    panel.next = UI.Button(panel, "Next", 90, 22, function() panel:ShowPart(panel.part + 1) end)
    panel.next:SetPoint("LEFT", panel.previous, "RIGHT", 6, 0)
    panel.label = UI.Text(panel, "", "body", "muted")
    panel.label:SetPoint("LEFT", panel.next, "RIGHT", 10, 0)

    function panel:ShowPart(part)
        self.part = math.max(1, math.min(#self.parts, part))
        local paged = #self.parts > 1
        area:SetPoint("BOTTOMRIGHT", 0, paged and 28 or 0)
        self.previous:SetShown(paged)
        self.next:SetShown(paged)
        self.label:SetShown(paged)
        self.previous:SetEnabled(self.part > 1)
        self.next:SetEnabled(self.part < #self.parts)
        self.label:SetText("Part " .. self.part .. " of " .. #self.parts .. ". Copy each part in turn.")
        edit:SetText(self.parts[self.part])
        area:Scroll(0)
        refresh()
        if self.selects then self:Select() end
    end
    -- toEnd: open at the end of the text (chat), not its start.
    function panel:SetText(text, toEnd)
        self.parts, self.toEnd = splitText(text or ""), toEnd and true or nil
        self:ShowPart(toEnd and #self.parts or 1)
    end
    function panel:Select()
        edit:SetFocus()
        edit:HighlightText()
    end
    return panel
end

-- /auro controls: every AuroUI control on one window, for checking the look
-- in game (palettes, accents, fonts and UI scales) and as a reference for
-- module authors. Nothing here is saved.
local _, engine = ...
local UI, Skin = engine.UI, engine.Skin
local gallery

local function column(parent, x, title)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetPoint("TOPLEFT", x, -52)
    frame:SetSize(250, 420)
    local header = UI.Header(frame, title)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    frame.y = -44
    -- fixed: keep the control's own width instead of filling the column.
    function frame:Add(control, height, fixed)
        control:SetPoint("TOPLEFT", 0, self.y)
        if not fixed then control:SetPoint("RIGHT", self, "RIGHT") end
        self.y = self.y - (height or control:GetHeight()) - 10
        return control
    end
    return frame
end

local function create()
    local state = { on = true, off = false, number = 12, choice = "c3", text = "" }
    local frame = CreateFrame("Frame", "AuroEngineGallery", UIParent)
    frame:SetSize(820, 520)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    Skin:Flat(frame, "opaque", "border")
    Skin:Shadow(frame)
    local title = UI.Text(frame, "AuroUI controls", "title", "accent")
    title:SetPoint("TOPLEFT", 16, -12)
    local note = UI.Text(frame, "Change the palette, accent or font on the Appearance page; this window follows.",
        "body", "muted")
    note:SetPoint("LEFT", title, "RIGHT", 12, 0)
    UI.CloseButton(frame, 26):SetPoint("TOPRIGHT", -4, -4)

    local buttons = column(frame, 16, "Buttons")
    local plain = buttons:Add(UI.Button(buttons, "Button", 160, 24, function() print("AuroUI: button clicked.") end),
        24, true)
    UI.Tooltip(plain, "Button", "Hover shows the accent border; pressing sinks it to the panel color.")
    local disabled = buttons:Add(UI.Button(buttons, "Disabled", 160, 24), 24, true)
    disabled:SetEnabled(false)
    buttons:Add(UI.ConfirmButton(buttons, "Confirm (click twice)", 160, 24,
        function() print("AuroUI: confirmed.") end), 24, true)
    local icons = CreateFrame("Frame", nil, buttons)
    icons:SetHeight(26)
    local search = UI.IconButton(icons, "search", 26)
    search:SetPoint("LEFT")
    local left = UI.IconButton(icons, "chevron_left", 26)
    left:SetPoint("LEFT", search, "RIGHT", 6, 0)
    local right = UI.IconButton(icons, "chevron_right", 26)
    right:SetPoint("LEFT", left, "RIGHT", 6, 0)
    UI.CloseButton(icons, 26, function() print("AuroUI: close clicked.") end):SetPoint("LEFT", right, "RIGHT", 6, 0)
    buttons:Add(icons, 26)
    buttons:Add(UI.Button(buttons, "Dialog", 160, 24, function()
        UI.Confirm("Dialog", "AuroUI's own confirmation dialog. Escape or Cancel closes it.", "OK",
            function() print("AuroUI: dialog accepted.") end)
    end), 24, true)
    local swatches = CreateFrame("Frame", nil, buttons)
    swatches:SetHeight(22)
    state.color = { 0.35, 0.6, 1 }
    local swatch = UI.ColorSwatch(swatches, function() return state.color end, function(c) state.color = c end,
        "Gallery color", 60, 22)
    swatch:SetPoint("LEFT")
    local swatchLabel = UI.Text(swatches, "Color swatch", "label")
    swatchLabel:SetPoint("LEFT", swatch, "RIGHT", 8, 0)
    buttons:Add(swatches, 22)

    local choices = column(frame, 284, "Choices")
    choices:Add(UI.Toggle(choices, "Checked", function() return state.on end, function(v) state.on = v end))
    choices:Add(UI.Toggle(choices, "Unchecked", function() return state.off end, function(v) state.off = v end))
    local locked = choices:Add(UI.Toggle(choices, "Disabled", function() return true end, function() end))
    locked:SetEnabled(false)
    choices:Add(UI.Slider(choices, "Slider", 8, 32, 1, function() return state.number end,
        function(v) state.number = v end))
    local list = {}
    for i = 1, 16 do list[i] = { value = "c" .. i, label = "Choice " .. i } end
    choices:Add(UI.Select(choices, "Select (16 choices)", list, function() return state.choice end,
        function(v) state.choice = v end))
    local off = choices:Add(UI.Slider(choices, "Disabled slider", 0, 1, 0.05, function() return 0.4 end, function() end,
        function(v) return math.floor(v * 100 + 0.5) .. "%" end))
    off:SetEnabled(false)

    local text = column(frame, 552, "Text and scrolling")
    text:Add(UI.EditBox(text, 250, 24, "Edit box with a placeholder"), 24, true)
    text:Add(UI.SearchBox(text, 250, 24, "Search box"), 24, true)
    local sizes = CreateFrame("Frame", nil, text)
    sizes:SetHeight(60)
    local y = 0
    for _, role in ipairs({ "title", "heading", "label", "body", "small" }) do
        local sample = UI.Text(sizes, role .. " - " .. engine.Media.type[role], role, role == "small" and "muted" or "text")
        sample:SetPoint("TOPLEFT", 0, y)
        y = y - engine.Media.type[role] - 4
    end
    sizes:SetHeight(-y)
    text:Add(sizes, -y)
    local area = UI.ScrollArea(text)
    area:SetHeight(150)
    text:Add(area, 150)
    local lines = {}
    for i = 1, 30 do
        lines[i] = UI.Text(area.content, "Scrolled line " .. i, "body")
        lines[i]:SetPoint("TOPLEFT", 4, -(i - 1) * 16)
    end
    area.content:SetHeight(30 * 16)
    area:Update()

    frame:Hide()
    engine.Pixel:RegisterWindow(frame)
    UISpecialFrames[#UISpecialFrames + 1] = "AuroEngineGallery"
    return frame
end

function engine:ShowControls()
    gallery = gallery or create()
    if gallery:IsShown() then gallery:Hide() else gallery:Show() end
    return gallery
end

-- Floating windows built from the AuroUI controls: a shared window frame, the
-- color swatch and AuroUI's own color picker, confirmation dialogs (in place
-- of Blizzard's StaticPopup) and a copy/paste text window for profile
-- strings. Nothing here uses a Blizzard template or Blizzard's color picker.
local _, engine = ...
local UI, Skin = engine.UI, engine.Skin

-- A movable, flat, opaque window with a title and a close button. Escape
-- closes it; it fits small screens.
function UI.Window(name, width, height, title, strata)
    local frame = CreateFrame("Frame", name, UIParent)
    frame:SetSize(width, height)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata(strata or "DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    Skin:Flat(frame, "opaque", "border")
    Skin:Shadow(frame)
    frame.title = UI.Text(frame, title or "", "title", "accent")
    frame.title:SetPoint("TOPLEFT", 16, -12)
    frame.title:SetPoint("RIGHT", -36, 0)
    frame.title:SetWordWrap(false)
    frame.close = UI.CloseButton(frame, 26)
    frame.close:SetPoint("TOPRIGHT", -4, -4)
    frame:Hide()
    engine.Pixel:RegisterWindow(frame)
    if name then UISpecialFrames[#UISpecialFrames + 1] = name end
    return frame
end

-- Keeps a window where the player dragged it (ENG-72). saved is a table in the
-- module's settings; it holds x and y, the window's centre offset from
-- UIParent's centre in the window's own scale. Call it again after a profile
-- switch with the new profile's table.
function UI.RememberPosition(frame, saved)
    assert(type(saved) == "table", "AuroEngine: a table to save the position in is required.")
    frame.auroSavedPosition = saved
    local function place(self)
        local position = self.auroSavedPosition
        local x, y = engine.SafeNumber(position.x), engine.SafeNumber(position.y)
        self:ClearAllPoints()
        if x and y then self:SetPoint("CENTER", UIParent, "CENTER", x, y) else self:SetPoint("CENTER") end
    end
    if not frame.auroRemembers then
        frame.auroRemembers = true
        frame:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local x, y = self:GetCenter()
            local px, py = UIParent:GetCenter()
            local scale, root = self:GetEffectiveScale(), UIParent:GetEffectiveScale()
            if x and y and px and py and scale and scale > 0 then
                -- UIParent's centre in the window's own units.
                local ratio = root / scale
                self.auroSavedPosition.x = math.floor(x - px * ratio + 0.5)
                self.auroSavedPosition.y = math.floor(y - py * ratio + 0.5)
            end
            place(self)
        end)
        frame:HookScript("OnShow", place)
    end
    place(frame)
end

-- Colors ---------------------------------------------------------------------------

local function clamp(value) return math.max(0, math.min(1, value)) end

function UI.RGBToHSV(r, g, b)
    local high, low = math.max(r, g, b), math.min(r, g, b)
    local delta = high - low
    local h = 0
    if delta > 0 then
        if high == r then h = ((g - b) / delta) % 6
        elseif high == g then h = (b - r) / delta + 2
        else h = (r - g) / delta + 4 end
        h = h * 60
    end
    return h, high > 0 and delta / high or 0, high
end

function UI.HSVToRGB(h, s, v)
    h = (h % 360) / 60
    local c = v * s
    local x = c * (1 - math.abs(h % 2 - 1))
    local r, g, b
    if h < 1 then r, g, b = c, x, 0
    elseif h < 2 then r, g, b = x, c, 0
    elseif h < 3 then r, g, b = 0, c, x
    elseif h < 4 then r, g, b = 0, x, c
    elseif h < 5 then r, g, b = x, 0, c
    else r, g, b = c, 0, x end
    local m = v - c
    return r + m, g + m, b + m
end

function UI.ColorToHex(r, g, b)
    return string.format("#%02X%02X%02X", math.floor(clamp(r) * 255 + 0.5), math.floor(clamp(g) * 255 + 0.5),
        math.floor(clamp(b) * 255 + 0.5))
end

function UI.HexToColor(text)
    local hex = type(text) == "string" and text:match("^%s*#?(%x%x%x%x%x%x)%s*$")
    if not hex then return end
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

-- The color picker -------------------------------------------------------------------

local picker
local PRESETS = {
    { 1, 0.82, 0 }, { 1, 0.55, 0.2 }, { 0.95, 0.32, 0.3 }, { 1, 0.45, 0.65 }, { 0.75, 0.6, 1 }, { 0.35, 0.6, 1 },
    { 0.2, 0.8, 1 }, { 0.25, 0.85, 0.65 }, { 0.45, 0.85, 0.35 }, { 0.8, 0.83, 0.88 }, { 1, 1, 1 }, { 0, 0, 0 },
}

local function block(parent, width, height)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(width, height)
    Skin:Flat(frame, "control", "border")
    frame.color = frame:CreateTexture(nil, "ARTWORK")
    frame.color:SetPoint("TOPLEFT", engine.Pixel:Px(1, frame), -engine.Pixel:Px(1, frame))
    frame.color:SetPoint("BOTTOMRIGHT", -engine.Pixel:Px(1, frame), engine.Pixel:Px(1, frame))
    function frame:SetColor(r, g, b) self.color:SetColorTexture(r, g, b, 1) end
    return frame
end

local function createPicker()
    local frame = UI.Window("AuroEngineColorPicker", 340, 360, "Color", "FULLSCREEN_DIALOG")
    local state = { h = 0, s = 0, v = 1 }
    frame.state = state

    frame.before = block(frame, 148, 28)
    frame.before:SetPoint("TOPLEFT", 16, -48)
    frame.after = block(frame, 148, 28)
    frame.after:SetPoint("TOPRIGHT", -16, -48)
    local beforeLabel = UI.Text(frame, "Before", "small", "muted")
    beforeLabel:SetPoint("BOTTOMLEFT", frame.before, "TOPLEFT", 0, 3)
    local afterLabel = UI.Text(frame, "New", "small", "muted")
    afterLabel:SetPoint("BOTTOMLEFT", frame.after, "TOPLEFT", 0, 3)

    local function changed(fromHex)
        local r, g, b = UI.HSVToRGB(state.h, state.s, state.v)
        state.r, state.g, state.b = r, g, b
        frame.after:SetColor(r, g, b)
        if not fromHex then frame.hex:SetText(UI.ColorToHex(r, g, b)) end
        for _, slider in ipairs(frame.sliders) do slider:Refresh() end
        if frame.onChange then frame.onChange(r, g, b) end
    end
    frame.Changed = changed

    local function slider(label, key, maximum, scale, y)
        local row = UI.Slider(frame, label, 0, maximum, 1, function() return math.floor(state[key] * scale + 0.5) end,
            function(value)
                state[key] = value / scale
                changed()
            end, scale == 1 and function(value) return value .. "°" end or function(value) return value .. "%" end)
        row:SetPoint("TOPLEFT", 16, y)
        row:SetPoint("RIGHT", -16, 0)
        return row
    end
    frame.sliders = {
        slider("Hue", "h", 360, 1, -88),
        slider("Saturation", "s", 100, 100, -134),
        slider("Brightness", "v", 100, 100, -180),
    }

    local hexLabel = UI.Text(frame, "Hex", "label")
    hexLabel:SetPoint("TOPLEFT", 16, -234)
    frame.hex = UI.EditBox(frame, 100, 22)
    frame.hex:SetMaxLetters(7)
    frame.hex:SetPoint("LEFT", hexLabel, "RIGHT", 10, 0)
    local function readHex(self)
        local r, g, b = UI.HexToColor(self:GetText())
        if r then
            state.h, state.s, state.v = UI.RGBToHSV(r, g, b)
            changed(true)
        else
            self:SetText(UI.ColorToHex(state.r or 1, state.g or 1, state.b or 1))
        end
    end
    frame.hex:SetScript("OnEnterPressed", function(self) readHex(self); self:ClearFocus() end)
    frame.hex:HookScript("OnEditFocusLost", readHex)
    frame.ReadHex = function() readHex(frame.hex) end

    frame.presets = {}
    for i, color in ipairs(PRESETS) do
        local swatch = CreateFrame("Button", nil, frame)
        swatch:SetSize(22, 22)
        swatch:SetPoint("TOPLEFT", 16 + (i - 1) * 26, -266)
        Skin:Flat(swatch, "control", "border")
        swatch.color = swatch:CreateTexture(nil, "ARTWORK")
        swatch.color:SetPoint("TOPLEFT", 2, -2)
        swatch.color:SetPoint("BOTTOMRIGHT", -2, 2)
        swatch.color:SetColorTexture(color[1], color[2], color[3], 1)
        swatch:SetScript("OnEnter", function(self) Skin:Flat(self, "hover", "accent") end)
        swatch:SetScript("OnLeave", function(self) Skin:Flat(self, "control", "border") end)
        swatch:SetScript("OnClick", function()
            state.h, state.s, state.v = UI.RGBToHSV(color[1], color[2], color[3])
            changed()
        end)
        frame.presets[i] = swatch
    end

    -- Closing any way other than OK restores the color the picker opened with.
    local function finish(accepted)
        local onDone = accepted and frame.onAccept or frame.onCancel
        local original = frame.original
        frame.onChange, frame.onAccept, frame.onCancel = nil, nil, nil
        frame.accepted = true
        frame:Hide()
        if onDone then
            if accepted then onDone(state.r, state.g, state.b) else onDone(original[1], original[2], original[3]) end
        end
    end
    frame.Finish = finish
    frame.ok = UI.Button(frame, "OK", 100, 24, function() finish(true) end)
    frame.ok:SetPoint("BOTTOMRIGHT", -16, 16)
    frame.cancel = UI.Button(frame, "Cancel", 100, 24, function() finish(false) end)
    frame.cancel:SetPoint("RIGHT", frame.ok, "LEFT", -8, 0)
    frame:HookScript("OnHide", function(self)
        if not self.accepted then finish(false) end
    end)
    return frame
end

-- Opens AuroUI's color picker at r, g, b. onChange(r, g, b) runs on every
-- change for a live preview; onAccept(r, g, b) on OK; onCancel(r, g, b) with
-- the original color on Cancel, Escape or close. Opening it again cancels
-- the color being picked.
function UI.OpenColorPicker(r, g, b, onChange, onAccept, onCancel, title)
    picker = picker or createPicker()
    if picker:IsShown() then picker.Finish(false) end
    picker.title:SetText(title or "Color")
    picker.original = { r, g, b }
    picker.state.h, picker.state.s, picker.state.v = UI.RGBToHSV(r, g, b)
    picker.before:SetColor(r, g, b)
    picker.onChange = nil
    picker.Changed()
    picker.onChange, picker.onAccept, picker.onCancel = onChange, onAccept, onCancel
    picker.accepted = false
    picker:Show()
    return picker
end

-- A swatch button showing get()'s { r, g, b }; clicking it picks a new color.
-- Changes preview live and are saved with set() on OK; Cancel restores.
function UI.ColorSwatch(parent, get, set, title, width, height)
    local button = UI.Button(parent, "", width or 60, height or 22)
    button.color = button:CreateTexture(nil, "ARTWORK")
    button.color:SetPoint("TOPLEFT", 3, -3)
    button.color:SetPoint("BOTTOMRIGHT", -3, 3)
    function button:Refresh()
        local color = get() or { 1, 1, 1 }
        local alpha = self:IsEnabled() and 1 or 0.35
        self.color:SetColorTexture(color[1], color[2], color[3], alpha)
        Skin:Flat(self, "control", "border")
    end
    button.onClick = function(self)
        local color = get() or { 1, 1, 1 }
        local function preview(r, g, b) self.color:SetColorTexture(r, g, b, 1) end
        UI.OpenColorPicker(color[1], color[2], color[3], preview,
            function(r, g, b) set({ r, g, b }); self:Refresh() end,
            function() self:Refresh() end,
            type(title) == "function" and title() or title)
    end
    button:HookScript("OnEnable", button.Refresh)
    button:HookScript("OnDisable", button.Refresh)
    button:Refresh()
    return button
end

-- Confirmations ------------------------------------------------------------------------

local dialog

local function createDialog()
    local frame = UI.Window("AuroEngineDialog", 400, 150, "AuroUI", "FULLSCREEN_DIALOG")
    frame.message = UI.Text(frame, "", "label")
    frame.message:SetPoint("TOPLEFT", 16, -46)
    frame.message:SetPoint("RIGHT", -16, 0)
    frame.message:SetWordWrap(true)
    frame.message:SetJustifyV("TOP")
    local function finish(accepted)
        local handler = accepted and frame.onAccept or frame.onCancel
        frame.onAccept, frame.onCancel = nil, nil
        frame.done = true
        frame:Hide()
        if handler then handler() end
    end
    frame.Finish = finish
    frame.accept = UI.Button(frame, "Yes", 120, 24, function() finish(true) end)
    frame.accept:SetPoint("BOTTOMRIGHT", -16, 16)
    frame.cancel = UI.Button(frame, "Cancel", 120, 24, function() finish(false) end)
    frame.cancel:SetPoint("RIGHT", frame.accept, "LEFT", -8, 0)
    frame:HookScript("OnHide", function(self)
        if not self.done then finish(false) end
    end)
    return frame
end

-- Asks a yes/no question in an AuroUI dialog. onAccept runs on the accept
-- button; onCancel on Cancel, Escape or close. A new question cancels the
-- one showing.
function UI.Confirm(title, message, acceptLabel, onAccept, onCancel)
    dialog = dialog or createDialog()
    if dialog:IsShown() then dialog.Finish(false) end
    dialog.title:SetText(title or "AuroUI")
    dialog.message:SetText(message or "")
    dialog.accept:SetText(acceptLabel or "Yes")
    local height = dialog.message.GetStringHeight and dialog.message:GetStringHeight() or 30
    dialog:SetHeight(math.max(130, 46 + height + 16 + 24 + 16))
    dialog.onAccept, dialog.onCancel, dialog.done = onAccept, onCancel, false
    dialog:Show()
    return dialog
end

-- Text to copy or paste ------------------------------------------------------------------

-- Codes, links and pasting use a small window with a one-line box: the client
-- draws only the part in view, so any length works, and Ctrl+C still copies
-- all of it. Reports, which are lines to read, get a larger window
-- (UI.CopyText).
local SMALL_WIDTH, SMALL_HEIGHT = 400, 150
local LARGE_WIDTH, LARGE_HEIGHT = 560, 360

local share

local function createShare()
    -- Above the settings window, whose buttons open it.
    local frame = UI.Window("AuroEngineShare", SMALL_WIDTH, SMALL_HEIGHT, "", "FULLSCREEN_DIALOG")
    frame.note = UI.Text(frame, "", "body", "muted")
    frame.note:SetPoint("TOPLEFT", 16, -40)
    frame.note:SetPoint("TOPRIGHT", -16, -40)
    frame.note:SetWordWrap(true)

    frame.line = UI.EditBox(frame, SMALL_WIDTH - 32, 24)
    frame.line:SetMaxLetters(0)
    frame.line:SetPoint("TOPLEFT", 16, -80)
    frame.line:SetScript("OnEscapePressed", function() frame:Hide() end)
    frame.line:HookScript("OnTextChanged", function(self, typed)
        -- An export stays exactly as exported: typing restores it.
        if typed and frame.readOnly and self:GetText() ~= frame.readOnly then
            self:SetText(frame.readOnly)
            self:HighlightText()
        end
        if frame.UpdateImport then frame:UpdateImport() end
    end)
    -- Clicking back into an export selects it all again, ready to copy.
    frame.line:HookScript("OnEditFocusGained", function(self)
        if frame.readOnly then self:HighlightText() end
    end)

    local box = CreateFrame("Frame", nil, frame)
    box:SetPoint("TOPLEFT", 16, -72)
    box:SetPoint("BOTTOMRIGHT", -16, 50)
    Skin:Flat(box, "panel", "border")
    frame.box, frame.lines = box, UI.CopyText(box)
    frame.lines.selects = true
    frame.lines:SetPoint("TOPLEFT", 8, -8)
    frame.lines:SetPoint("BOTTOMRIGHT", -4, 8)
    frame.lines.edit:SetScript("OnEscapePressed", function() frame:Hide() end)

    frame.nameLabel = UI.Text(frame, "Name", "label")
    frame.nameLabel:SetPoint("TOPLEFT", 16, -117)
    frame.name = UI.EditBox(frame, 180, 22, "Profile name")
    frame.name:SetMaxLetters(50)
    frame.name:SetPoint("LEFT", frame.nameLabel, "RIGHT", 8, 0)
    frame.action = UI.Button(frame, "Import", 90, 24)
    frame.action:SetPoint("BOTTOMRIGHT", -16, 14)
    frame.status = UI.Text(frame, "", "body", "muted")
    frame.status:SetPoint("BOTTOMLEFT", 16, 14)
    frame.status:SetPoint("RIGHT", frame.action, "LEFT", -10, 0)
    frame.status:SetWordWrap(true)
    function frame:UpdateImport()
        if self.mode == "import" then self.action:SetEnabled(self.text:GetText():match("%S") ~= nil) end
    end
    return frame
end

-- A moment after an export opens: the box holds the whole text, has room for it
-- and isn't one the client is known to leave blank. The client can't tell an
-- addon whether text was drawn, so a pass does not prove the player saw it.
local function checkFilled(text, expected)
    if not (share:IsShown() and share.text == text and share.expected == expected) then return end
    local width = engine.SafeNumber(text:GetWidth(), 0)
    local height = engine.SafeNumber(text:GetHeight(), 0)
    local got = #(text:GetText() or "")
    local tooLong = text ~= share.line and #expected > UI.COPY_PART
    -- The check's old name claimed more than it proved; its passes go.
    if engine.Checks then engine.Checks:Store()["AuroEngine:share.shown"] = nil end
    engine:Verify("AuroEngine", "share.filled",
        expected ~= "" and got == #expected and width >= 50 and height >= 5 and text:IsVisible() == true and not tooLong,
        string.format("The copy window holds %d of %d characters in a box %d by %d%s.", got, #expected, width, height,
            tooLong and ", more than the client draws in a multi-line box" or ""))
end

-- Shows text to copy (mode "export") or a box to paste into (mode "import").
-- options: title, note, text (export), code (the text is a code: say how long
-- it is), onImport(text, name) -> ok, message (import; the window stays open
-- with the message when it fails), noName (import without the Name box).
-- One line of text gets a small window; several get a larger one.
function UI.ShowShare(mode, options)
    share = share or createShare()
    share.mode = mode
    share.title:SetText(options.title or "")
    share.note:SetText(options.note or "")
    share.status:SetText("")
    local import = mode == "import"
    local text = not import and options.text or ""
    local large = text:find("\n", 1, true) ~= nil
    local named = import and not options.noName
    share:SetSize(large and LARGE_WIDTH or SMALL_WIDTH,
        large and LARGE_HEIGHT or SMALL_HEIGHT + (named and 32 or 0))
    share.nameLabel:SetShown(named)
    share.name:SetShown(named)
    share.name:SetText("")
    share.box:SetShown(large)
    share.line:SetShown(not large)
    share.text = large and share.lines.edit or share.line
    share.readOnly = not import and not large and text or nil
    if import then
        share.action:SetText("Import")
        share.action.onClick = function()
            local ok, message = options.onImport(share.text:GetText(), share.name:GetText())
            Skin:Text(share.status, ok and "accent" or "muted")
            share.status:SetText(message or "")
            if ok then share.text:SetText("") end
        end
    else
        Skin:Text(share.status, "muted")
        if options.code then share.status:SetText(#text .. " characters, all selected.") end
        share.action:SetText("Done")
        share.action.onClick = function() share:Hide() end
        share.action:SetEnabled(true)
    end
    -- Shown first, then filled: a box lays its text out at its real size.
    share:Show()
    share:Raise()
    if large then
        share.lines:SetText(text)
    else
        share.lines:SetText("")
        share.line:SetText(text)
        share.line:SetCursorPosition(0)
        share.line:SetFocus()
        if not import then share.line:HighlightText() end
    end
    share:UpdateImport()
    if not import then
        share.expected = large and share.lines.parts[1] or text
        if engine.Verify and C_Timer and C_Timer.After then
            local box, expected = share.text, share.expected
            C_Timer.After(0.1, function() engine:Protect("AuroEngine", "share.check", checkFilled, box, expected) end)
        end
    end
    return share
end

-- Says in the same window why there is nothing to copy.
function UI.ShowShareProblem(title, problem)
    return UI.ShowShare("export", { title = title, note = "There is nothing to copy.", text = problem })
end

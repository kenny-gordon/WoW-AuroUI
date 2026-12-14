-- /auro logs: the diagnostics report in a window, filtered by level or module,
-- with the text selectable for copying. Built from the AuroUI controls.
local _, engine = ...
local UI, Skin = engine.UI, engine.Skin
local window

local FILTERS = { { label = "All" }, { label = "Errors", value = "error" }, { label = "Warnings", value = "warn" } }

local function create()
    local frame = CreateFrame("Frame", "AuroEngineLogWindow", UIParent)
    frame:SetSize(660, 440)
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
    frame.title = UI.Text(frame, "AuroUI diagnostics", "title", "accent")
    frame.title:SetPoint("TOPLEFT", 16, -12)
    frame.close = UI.CloseButton(frame, 26)
    frame.close:SetPoint("TOPRIGHT", -4, -4)
    frame.buttons = {}
    for i, filter in ipairs(FILTERS) do
        local button = UI.Button(frame, filter.label, 90, 24, function() engine:ShowLogs(filter.value) end)
        button:SetPoint("TOPLEFT", 16 + (i - 1) * 96, -44)
        button.filter = filter.value
        -- The active filter keeps an accent border.
        function button:Refresh()
            local active = frame.filter == self.filter
            Skin:Flat(self, "control", active and "accent" or "border")
            Skin:Text(self.label, active and "accent" or "text")
        end
        frame.buttons[i] = button
    end
    frame.clear = UI.ConfirmButton(frame, "Clear", 140, 24, function()
        engine.Log:Clear()
        engine:ShowLogs(frame.filter)
    end)
    frame.clear:SetPoint("TOPRIGHT", -16, -44)
    -- The whole picture for a bug report: module checks, missing APIs and this
    -- session's problems with what led to them.
    frame.report = UI.Button(frame, "Bug report", 110, 24, function() engine.Diagnostics:ShowReport() end)
    frame.report:SetPoint("RIGHT", frame.clear, "LEFT", -8, 0)
    local box = CreateFrame("Frame", nil, frame)
    box:SetPoint("TOPLEFT", 16, -78)
    box:SetPoint("BOTTOMRIGHT", -16, 16)
    Skin:Flat(box, "panel", "border")
    local scroll = UI.ScrollArea(box)
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -4, 8)
    local text = CreateFrame("EditBox", nil, scroll.content)
    text:SetMultiLine(true)
    text:SetAutoFocus(false)
    text:SetPoint("TOPLEFT")
    text:SetPoint("RIGHT", scroll.content, "RIGHT")
    engine.Media:SetFont(text, "body")
    Skin:Text(text, "text")
    text:SetScript("OnEscapePressed", function() frame:Hide() end)
    -- The content grows with the text, so the scroll bar knows its range.
    text:SetScript("OnTextChanged", function(self)
        scroll.content:SetHeight(math.max(1, (self:GetHeight() or 0)))
        scroll:Update()
    end)
    text:SetScript("OnSizeChanged", function(self)
        scroll.content:SetHeight(math.max(1, (self:GetHeight() or 0)))
        scroll:Update()
    end)
    frame.scroll, frame.text = scroll, text
    frame:Hide()
    engine.Pixel:RegisterWindow(frame)
    UISpecialFrames[#UISpecialFrames + 1] = "AuroEngineLogWindow"
    return frame
end

-- filter: nil (everything), "error", "warn", or a module name.
function engine:ShowLogs(filter)
    window = window or create()
    window.filter = filter
    for _, button in ipairs(window.buttons) do button:Refresh() end
    window.text:SetText(self.Log:Report(filter))
    window.scroll:Scroll(0)
    window:Show()
    return window
end

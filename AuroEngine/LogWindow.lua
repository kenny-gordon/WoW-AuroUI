-- /auro logs: the diagnostics report in a window, filtered by level or module,
-- with the text selectable for copying.
local _, engine = ...
local window

local FILTERS = { { label = "All" }, { label = "Errors", value = "error" }, { label = "Warnings", value = "warn" } }

local function create()
    local frame = CreateFrame("Frame", "AuroEngineLogWindow", UIParent, "BackdropTemplate")
    frame:SetSize(640, 420)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    engine.Skin:Flat(frame, "opaque", "line")
    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("AuroUI diagnostics")
    engine.Skin:Text(title, "accent")
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    frame.buttons = {}
    for i, filter in ipairs(FILTERS) do
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(90, 22)
        button:SetPoint("TOPLEFT", 16 + (i - 1) * 96, -44)
        button:SetText(filter.label)
        button:SetScript("OnClick", function() engine:ShowLogs(filter.value) end)
        frame.buttons[i] = button
    end
    local clear = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    clear:SetSize(90, 22)
    clear:SetPoint("TOPRIGHT", -16, -44)
    clear:SetText("Clear")
    clear:SetScript("OnClick", function()
        engine.Log:Clear()
        engine:ShowLogs(frame.filter)
    end)
    frame.clear = clear
    local scroll = CreateFrame("ScrollFrame", "AuroEngineLogScroll", frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -76)
    scroll:SetPoint("BOTTOMRIGHT", -34, 16)
    local text = CreateFrame("EditBox", nil, scroll)
    text:SetMultiLine(true)
    text:SetAutoFocus(false)
    text:SetFontObject(ChatFontNormal)
    text:SetWidth(580)
    text:SetScript("OnEscapePressed", function() frame:Hide() end)
    scroll:SetScrollChild(text)
    frame.text = text
    frame:Hide()
    UISpecialFrames[#UISpecialFrames + 1] = "AuroEngineLogWindow"
    return frame
end

-- filter: nil (everything), "error", "warn", or a module name.
function engine:ShowLogs(filter)
    window = window or create()
    window.filter = filter
    window.text:SetText(self.Log:Report(filter))
    window:Show()
    return window
end

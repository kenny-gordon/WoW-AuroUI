-- The header's menu button: what the header's clicks, the settings page and
-- /auro meter do, in one list. Each window's button works on that window.
local addonName, meter = ...
local engine = AuroEngine
local UI, Skin = engine.UI, engine.Skin

local GLYPH, HISTORY_HEIGHT = 14, 300

local function openSettings()
    engine:SelectOptionsPage(addonName)
    engine:ToggleOptions(true)
end

local function displayMenu(root, window)
    local list = root:CreateButton("Display")
    for _, mode in ipairs(meter:AvailableModes()) do
        list:CreateRadio(mode.label, function() return window:Mode() == mode end,
            function() window:SetMode(mode.id) end)
    end
end

-- Current, Overall, then the past fights, newest first.
local function segmentMenu(root, window)
    local list = root:CreateButton("Segment")
    for _, key in ipairs({ "current", "overall" }) do
        list:CreateRadio(meter.SEGMENTS[key].label,
            function() return not window.history and window:Setting("segment") == key end,
            function() window:SetSegment(key) end)
    end
    local fights = meter:GetHistory()
    if #fights == 0 then return end
    list:CreateDivider()
    for _, session in ipairs(fights) do
        local time = meter.FormatTime(session.duration)
        list:CreateRadio((session.name or ("Fight " .. session.id)) .. (time and ("  " .. time) or ""),
            function() return window.history ~= nil and window.history.id == session.id end,
            function() window:SetHistory(session) end)
    end
    list:SetScrollMode(HISTORY_HEIGHT)
end

local function confirmReset()
    UI.Confirm("Reset meter data", "Clear every recorded fight, for every meter?", "Reset", meter.Reset)
end

-- Without the client's menus, the button opens the settings page.
function meter:OpenMenu(owner)
    local window, util = self, rawget(_G, "MenuUtil")
    if type(util) ~= "table" or type(util.CreateContextMenu) ~= "function" then return openSettings() end
    util.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(window.headerTitle)
        displayMenu(root, window)
        if not window:Mode().threat then segmentMenu(root, window) end
        root:CreateButton("Report", function() meter:Report("", window) end)
        root:CreateDivider()
        root:CreateCheckbox("Second window", function() return meter.db.second == true end, meter.ToggleSecond)
        root:CreateCheckbox("Unlock to move and resize", function() return meter.unlocked == true end,
            function() meter.Unlock(not meter.unlocked) end)
        root:CreateButton("Hide meter", meter.ToggleWindow)
        root:CreateButton("Reset meter data", confirmReset)
        root:CreateDivider()
        root:CreateButton("Settings", openSettings)
    end)
end

-- The button, at the left end of the window's header.
function meter:CreateMenuButton(header, size)
    local window = self
    local button = CreateFrame("Button", nil, header)
    button:SetSize(size, size)
    button:SetPoint("LEFT", header, "LEFT", 0, 0)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.glyph = UI.Glyph(button, "menu", GLYPH, "text")
    button.glyph:SetPoint("CENTER")
    button:SetScript("OnEnter", function() Skin:Vertex(button.glyph, "accent") end)
    button:SetScript("OnLeave", function() Skin:Vertex(button.glyph, "text") end)
    button:SetScript("OnClick", function()
        button:HideHint()
        window:OpenMenu(button)
    end)
    UI.Tooltip(button, "Menu", "Display, segment, report, reset and settings.")
    return button
end

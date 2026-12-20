-- The welcome: a small window shown once per account, at the first login with
-- AuroUI. It says that nothing is on yet and offers three ways to start.
-- Closing it in any way counts as seen; /auro welcome shows it again.
local _, engine = ...
local UI = engine.UI

local Welcome = {}
engine.Welcome = Welcome

Welcome.GUIDE_URL = "https://github.com/kenny-gordon/WoW-AuroUI/blob/main/Docs/UserGuide.md"

local TEXT = "AuroUI is installed. Nothing is on yet, so your game looks the same as before.\n\n"
    .. "AuroUI is a set of modules. Each one replaces one part of the interface, such as action bars, "
    .. "unit frames or bags. Turn on only the ones you want. You can turn any of them off again."

local window

local function saved()
    return engine.ace and engine.ace.global.welcome
end

local function markSeen()
    local welcome = saved()
    if welcome then welcome.seen = true end
end

-- Each button closes the welcome, then does its job.
local function step(action)
    return function()
        window:Hide()
        action()
    end
end

local function openSettings(page)
    engine:ToggleOptions(true)
    engine:SelectOptionsPage(page)
end

local function showGuide()
    UI.ShowShare("export", {
        title = "AuroUI player guide",
        note = "Copy this link (Ctrl+C) and open it in your web browser.",
        text = Welcome.GUIDE_URL,
    })
end

local function createWindow()
    local frame = UI.Window("AuroEngineWelcome", 480, 290, "Welcome to AuroUI")
    frame.message = UI.Text(frame, TEXT, "label")
    frame.message:SetPoint("TOPLEFT", 16, -46)
    frame.message:SetPoint("RIGHT", -16, 0)
    frame.message:SetWordWrap(true)
    frame.message:SetJustifyH("LEFT")
    frame.message:SetJustifyV("TOP")

    frame.modules = UI.Button(frame, "1. Choose modules", 200, 26, step(function() openSettings(nil) end))
    frame.modules:SetPoint("TOPLEFT", frame.message, "BOTTOMLEFT", 0, -16)
    frame.modulesNote = UI.Text(frame, "Tick the ones you want on the Overview.", "body", "muted")
    frame.modulesNote:SetWidth(238)
    frame.modulesNote:SetJustifyH("LEFT")
    frame.modulesNote:SetWordWrap(false)
    frame.modulesNote:SetPoint("LEFT", frame.modules, "RIGHT", 10, 0)

    frame.layout = UI.Button(frame, "2. Pick a layout", 200, 26, step(function() openSettings("Layout") end))
    frame.layout:SetPoint("TOPLEFT", frame.modules, "BOTTOMLEFT", 0, -8)
    frame.layoutNote = UI.Text(frame, "Where frames sit on screen.", "body", "muted")
    frame.layoutNote:SetWidth(238)
    frame.layoutNote:SetJustifyH("LEFT")
    frame.layoutNote:SetWordWrap(false)
    frame.layoutNote:SetPoint("LEFT", frame.layout, "RIGHT", 10, 0)

    frame.guide = UI.Button(frame, "3. Read the guide", 200, 26, step(showGuide))
    frame.guide:SetPoint("TOPLEFT", frame.layout, "BOTTOMLEFT", 0, -8)
    frame.guideNote = UI.Text(frame, "A link to copy into your browser.", "body", "muted")
    frame.guideNote:SetWidth(238)
    frame.guideNote:SetJustifyH("LEFT")
    frame.guideNote:SetWordWrap(false)
    frame.guideNote:SetPoint("LEFT", frame.guide, "RIGHT", 10, 0)

    frame.hint = UI.Text(frame, "This shows once. Type /auro welcome to see it again.", "body", "muted")
    frame.hint:SetPoint("BOTTOMLEFT", 16, 22)
    frame.done = UI.Button(frame, "Close", 100, 24, function() frame:Hide() end)
    frame.done:SetPoint("BOTTOMRIGHT", -16, 16)
    frame:HookScript("OnHide", markSeen)
    return frame
end

function Welcome:Show()
    window = window or createWindow()
    -- Tall enough for the text at any font size: text, three buttons, footer.
    local height = window.message.GetStringHeight and window.message:GetStringHeight() or 90
    window:SetHeight(math.max(300, 46 + height + 16 + 3 * 26 + 2 * 8 + 24 + 16 + 24))
    window:Show()
    return window
end

function Welcome:IsShown()
    return window ~= nil and window:IsShown()
end

-- At login: shows the welcome if this account has not seen it.
function Welcome:ShowIfNew()
    local welcome = saved()
    if welcome and not welcome.seen then self:Show() end
end

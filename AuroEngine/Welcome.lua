-- The welcome: a short guided start, shown at the first login with AuroUI.
-- Three steps in one window: what AuroUI is, choosing modules (one by one or
-- all at once) and picking a layout, then where to go next. Finishing or
-- skipping it counts as seen, once per account; closing it with Escape or the
-- close button does not, so it comes back at the next login. /auro welcome
-- shows it again at any time.
local _, engine = ...
local UI = engine.UI

local Welcome = {}
engine.Welcome = Welcome

Welcome.GUIDE_URL = "https://github.com/kenny-gordon/WoW-AuroUI/blob/main/Docs/UserGuide.md"
-- Seconds after login before it opens: the loading screen and Blizzard's own
-- login windows settle first.
Welcome.DELAY = 3

local WIDTH, HEIGHT = 520, 420
local LOGO = 80
local LAYOUT_NOTES = {
    aurochs = "AuroUI's own arrangement. The default.",
    classic = "Frames where Blizzard's Classic layout puts them.",
    modern = "Frames where Blizzard's Modern layout puts them.",
}

local PAGES = {
    {
        title = "Welcome to AuroUI",
        text = "AuroUI is installed. Nothing is on yet, so your game looks the same as before.\n\n"
            .. "AuroUI is a set of modules. Each one replaces one part of the interface, such as action "
            .. "bars, unit frames or bags. This takes a minute: choose your modules, pick a layout, done.",
    },
    {
        title = "Step 1 of 2: choose modules",
        text = "Tick the modules you want. Each change applies at once, and you can change them later in "
            .. "the settings (/auro).",
    },
    {
        title = "Step 2 of 2: pick a layout",
        text = "A layout decides where frames sit on screen. You can move single frames later with "
            .. "/auro unlock.",
    },
    {
        title = "You're set",
        text = "",
    },
}

local window

local function saved()
    return engine.ace and engine.ace.global.welcome
end

local function markSeen()
    local welcome = saved()
    if welcome then welcome.seen = true end
end

local function say(message)
    print("AuroUI: " .. message)
end

local function countOn()
    local on = 0
    for _, module in ipairs(engine:GetModules()) do
        if engine:IsModuleEnabled(module.name) then on = on + 1 end
    end
    return on
end

-- Pages ----------------------------------------------------------------------------

local function buildModules(_, page)
    page.all = UI.Button(page, "Turn on everything", 180, 24, function()
        local changed = engine:SetAllModulesEnabled(true)
        say(changed > 0 and ("turned on " .. changed .. " module(s).") or "every module is already on.")
        Welcome:Refresh()
    end)
    page.all:SetPoint("TOPLEFT", 0, 0)
    page.none = UI.Button(page, "Turn everything off", 180, 24, function()
        engine:SetAllModulesEnabled(false)
        Welcome:Refresh()
    end)
    page.none:SetPoint("LEFT", page.all, "RIGHT", 8, 0)
    page.toggles = {}
    local columnWidth = (WIDTH - 32 - 16) / 2
    for i, module in ipairs(engine:GetModules()) do
        local name = module.name
        local toggle = UI.Toggle(page, engine:ModuleTitle(name),
            function() return engine:IsModuleEnabled(name) end,
            function(on)
                local ok, state = engine:SetModuleEnabled(name, on)
                if not ok or state then say(engine:ModuleSwitchMessage(name, on, ok, state)) end
                Welcome:Refresh()
            end)
        local column, row = (i - 1) % 2, math.floor((i - 1) / 2)
        toggle:SetWidth(columnWidth)
        toggle:SetPoint("TOPLEFT", page.all, "BOTTOMLEFT", column * (columnWidth + 16), -10 - row * 24)
        toggle.moduleName = name
        page.toggles[#page.toggles + 1] = toggle
    end
end

local function buildLayouts(_, page)
    page.choices = {}
    local previous
    for _, layout in ipairs(engine.Layout.LAYOUTS) do
        local name = layout.value
        local button = UI.Button(page, layout.label, 190, 26, function()
            local ok, failure = engine.Layout:ApplyLayout(name)
            say(ok and (layout.label .. " is now the layout.") or failure)
            Welcome:Refresh()
        end)
        if previous then
            button:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -10)
        else
            button:SetPoint("TOPLEFT", 0, 0)
        end
        button.note = UI.Text(page, LAYOUT_NOTES[name] or "", "body", "muted")
        button.note:SetPoint("LEFT", button, "RIGHT", 10, 0)
        button.note:SetWidth(WIDTH - 32 - 190 - 10)
        button.note:SetJustifyH("LEFT")
        button.layout = name
        page.choices[#page.choices + 1] = button
        previous = button
    end
end

local function buildDone(frame, page)
    page.settings = UI.Button(page, "Open settings", 170, 26, function()
        markSeen()
        frame:Hide()
        engine:ToggleOptions(true)
        engine:SelectOptionsPage(nil)
    end)
    page.settings:SetPoint("TOPLEFT", 0, 0)
    page.settingsNote = UI.Text(page, "Every module's options. Also /auro.", "body", "muted")
    page.settingsNote:SetPoint("LEFT", page.settings, "RIGHT", 10, 0)
    page.guide = UI.Button(page, "Player guide link", 170, 26, function()
        UI.ShowShare("export", {
            title = "AuroUI player guide",
            note = "Copy this link (Ctrl+C) and open it in your web browser.",
            text = Welcome.GUIDE_URL,
        })
    end)
    page.guide:SetPoint("TOPLEFT", page.settings, "BOTTOMLEFT", 0, -10)
    page.guideNote = UI.Text(page, "How everything works, to read in a browser.", "body", "muted")
    page.guideNote:SetPoint("LEFT", page.guide, "RIGHT", 10, 0)
end

local BUILDERS = { false, buildModules, buildLayouts, buildDone }

local function createWindow()
    local frame = UI.Window("AuroEngineWelcome", WIDTH, HEIGHT, PAGES[1].title)
    -- AuroUI's icon, the bull's head in its frame (Theme.lua).
    frame.logo = frame:CreateTexture(nil, "ARTWORK")
    frame.logo:SetTexture(engine.Theme.LOGO)
    frame.logo:SetSize(LOGO, LOGO)
    frame.logo:SetPoint("TOPRIGHT", -16, -40)
    frame.message = UI.Text(frame, "", "label")
    frame.message:SetPoint("TOPLEFT", 16, -46)
    frame.message:SetPoint("RIGHT", frame.logo, "LEFT", -12, 0)
    frame.message:SetWordWrap(true)
    frame.message:SetJustifyH("LEFT")
    frame.message:SetJustifyV("TOP")
    frame.pages = {}
    for index in ipairs(PAGES) do
        local page = CreateFrame("Frame", nil, frame)
        page:SetPoint("TOPLEFT", 16, -130)
        page:SetPoint("BOTTOMRIGHT", -16, 56)
        if BUILDERS[index] then BUILDERS[index](frame, page) end
        page:Hide()
        frame.pages[index] = page
    end

    -- Footer: Skip (first page) or Back on the left, Start, Next or Done on
    -- the right.
    frame.back = UI.Button(frame, "Back", 110, 26, function() Welcome:Go(frame.index - 1) end)
    frame.back:SetPoint("BOTTOMLEFT", 16, 16)
    frame.skip = UI.Button(frame, "Skip", 110, 26, function()
        markSeen()
        frame:Hide()
        say("type /auro for settings, or /auro welcome to see the welcome again.")
    end)
    frame.skip:SetPoint("BOTTOMLEFT", 16, 16)
    frame.next = UI.Button(frame, "Next", 110, 26, function()
        if frame.index == #PAGES then
            markSeen()
            frame:Hide()
        else
            Welcome:Go(frame.index + 1)
        end
    end)
    frame.next:SetPoint("BOTTOMRIGHT", -16, 16)
    frame.hint = UI.Text(frame, "/auro welcome shows this again.", "body", "muted")
    frame.hint:SetPoint("BOTTOM", 0, 23)
    frame.index = 1
    return frame
end

-- Re-reads module and layout state into the open page.
function Welcome:Refresh()
    if not window then return end
    local index = window.index
    local page = window.pages[index]
    window.title:SetText(PAGES[index].title)
    local text = PAGES[index].text
    if index == #PAGES then
        local on = countOn()
        if on == 0 then
            text = "No modules are on yet, so your game still looks the same. Turn them on in the settings "
                .. "whenever you like."
        else
            text = on .. " module(s) on, using the " .. engine.Layout:GetLayoutLabel() .. " layout."
        end
        text = text .. "\n\nThe minimap button and /auro open the settings."
    end
    window.message:SetText(text)
    for i, other in ipairs(window.pages) do other:SetShown(i == index) end
    if page.toggles then
        for _, toggle in ipairs(page.toggles) do toggle:Refresh() end
    end
    if page.choices then
        local active = engine.Layout:GetActiveLayout()
        for _, button in ipairs(page.choices) do
            local label = engine.Layout:GetLayoutLabel(button.layout)
            button:SetText(button.layout == active and (label .. " (in use)") or label)
        end
    end
    window.skip:SetShown(index == 1)
    window.back:SetShown(index > 1)
    window.next:SetText(index == 1 and "Start" or (index == #PAGES and "Done" or "Next"))
end

function Welcome:Go(index)
    if not window then return end
    window.index = math.max(1, math.min(#PAGES, index))
    self:Refresh()
end

function Welcome:Show()
    window = window or createWindow()
    window.index = 1
    self:Refresh()
    window:Show()
    return window
end

function Welcome:IsShown()
    return window ~= nil and window:IsShown()
end

function Welcome:IsSeen()
    local welcome = saved()
    return welcome ~= nil and welcome.seen == true
end

-- At login: opens the welcome a few seconds later, unless this account has
-- finished or skipped it.
function Welcome:ShowIfNew()
    if not saved() or self:IsSeen() then return end
    local function open()
        if not self:IsSeen() and not self:IsShown() then self:Show() end
    end
    if C_Timer and C_Timer.After then C_Timer.After(self.DELAY, open) else open() end
end

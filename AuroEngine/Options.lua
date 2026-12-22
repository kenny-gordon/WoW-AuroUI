-- The /auro settings window: a title bar, a sidebar
-- grouped by category with search, the page, and a footer with the latest
-- change, work waiting for combat, Reload UI when needed, and the advanced
-- toggle. It is resizable, remembers its size and position per account, fits
-- small screens, and minimises to a restore bar. Every control is an AuroUI
-- control (Widgets.lua); no Blizzard templates.
local _, engine = ...
local UI, Skin = engine.UI, engine.Skin
local window, restoreBar
local selectedPage
-- With no page selected: the splash ("home") or the module list ("modules").
local overviewView = "home"
local searchText = ""
local previousPage
local lastChange

local MIN_WIDTH, MIN_HEIGHT = 720, 480
local TITLE_HEIGHT, SIDEBAR_WIDTH, FOOTER_HEIGHT, PAD = 32, 200, 30, 16
local NAV_HEIGHT, GROUP_HEIGHT, SECTION_HEIGHT = 24, 26, 20
local ROW_HEIGHT = 44

-- Engine-owned pages shown before the modules. Their settings are rebuilt on
-- each refresh because some depend on which modules have registered frames.
local pages = {
    { name = "Profiles", status = "ready", builtin = true,
      options = { description = "Who these settings are for: this character, a shared profile, or one per talent group.",
          settings = {} },
      build = function() return engine:BuildProfileSettings() end },
    { name = "Layout", status = "ready", builtin = true,
      options = { description = "Move every module's frames, align them to a grid and reset positions.",
          settings = {} },
      build = function() return engine:BuildLayoutSettings() end },
    { name = "Appearance", status = "ready", builtin = true,
      options = { description = "Colors, fonts, text, bar textures and icons shared by every AuroUI module.", settings = {} },
      build = function() return engine:BuildAppearanceSettings() end },
}

local function pagesAndModules()
    local result = {}
    if engine.settings then
        for _, page in ipairs(pages) do result[#result + 1] = page end
    end
    for _, module in ipairs(engine:GetModules()) do result[#result + 1] = module end
    return result
end

local function windowSettings()
    return engine.ace and engine.ace.global.window
end

function engine:ShowsAdvancedSettings()
    local saved = windowSettings()
    return saved and saved.advanced == true or false
end

-- Confirmations ------------------------------------------------------------------------

local function confirm(title, text, acceptLabel, accept, onResult, success)
    UI.Confirm(title, text, acceptLabel, function()
        local ok, err = accept()
        local message = ok and success or err
        if onResult then onResult(message) else print("AuroUI: " .. message) end
        engine:RefreshOptions()
    end, function()
        if onResult then onResult("Cancelled.") end
    end)
    return true
end

function engine:RequestDeleteProfile(name, onResult)
    local allowed, references = self:CanDeleteProfile(name)
    if not allowed then return nil, references end
    local text = "Delete the AuroUI profile '" .. name .. "'? This cannot be undone."
    if #references > 0 then
        text = text .. "\n\nThese will switch to Default: " .. table.concat(references, ", ") .. "."
    end
    return confirm("Delete profile", text, "Delete", function() return engine:DeleteProfile(name) end,
        onResult, "Profile deleted: " .. name .. ".")
end

function engine:RequestResetProfile(onResult)
    if not self.ace then return nil, "AuroUI settings are not available." end
    local name = self.profileName
    return confirm("Reset profile", "Reset every AuroUI setting in the profile '" .. name .. "' to its default?",
        "Reset", function() return engine:ResetProfile() end, onResult, "Profile " .. name .. " reset to defaults.")
end

-- Sidebar --------------------------------------------------------------------------------

-- Text only (user, 2026-12-19): the names line up and the flat look stays
-- calm. The TOCs keep their IconTexture for Blizzard's addon list.

-- A page's sections, under it in the sidebar: a click shows that section.
local function sectionButton(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetHeight(SECTION_HEIGHT)
    button.label = UI.Text(button, "", "body")
    button.label:SetPoint("LEFT", 22, 0)
    button.label:SetPoint("RIGHT", -6, 0)
    button.label:SetWordWrap(false)
    function button:SetText(text) self.label:SetText(text) end
    function button:GetText() return self.label:GetText() end
    function button:Paint()
        Skin:Flat(self, self.hovered and "hover" or "panel", self.hovered and "hover" or "panel")
        Skin:Text(self.label, self.selected and "accent" or (self.hovered and "text" or "muted"))
    end
    button:SetScript("OnEnter", function(self) self.hovered = true; self:Paint() end)
    button:SetScript("OnLeave", function(self) self.hovered = nil; self:Paint() end)
    button:SetScript("OnClick", function(self) engine:ShowOptionsSection(self.sectionIndex) end)
    return button
end

local function navigationButton(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetHeight(NAV_HEIGHT)
    button.marker = button:CreateTexture(nil, "ARTWORK")
    button.marker:SetPoint("TOPLEFT")
    button.marker:SetPoint("BOTTOMLEFT")
    button.marker:SetWidth(engine.Pixel:Px(2, button))
    Skin:Texture(button.marker, "accent")
    -- Why a module is muted, in a word: off, paused, failed, starting.
    button.state = UI.Text(button, "", "small", "muted")
    button.state:SetPoint("RIGHT", -8, 0)
    button.label = UI.Text(button, "", "label")
    button.label:SetPoint("LEFT", 10, 0)
    button.label:SetPoint("RIGHT", button.state, "LEFT", -4, 0)
    button.label:SetWordWrap(false)
    function button:SetText(text) self.label:SetText(text) end
    function button:GetText() return self.label:GetText() end
    function button:Paint()
        local lit = self.selected or self.hovered
        Skin:Flat(self, lit and "hover" or "panel", lit and "hover" or "panel")
        Skin:Text(self.label, self.selected and "accent" or (self.unavailable and "muted" or "text"))
        self.marker:SetShown(self.selected and true or false)
    end
    button:SetScript("OnEnter", function(self) self.hovered = true; self:Paint() end)
    button:SetScript("OnLeave", function(self) self.hovered = nil; self:Paint() end)
    button:SetScript("OnClick", function(self)
        if self.view == "modules" then engine:ShowModuleList() else engine:SelectOptionsPage(self.pageName) end
    end)
    return button
end

local function moduleGroup(module)
    if module.builtin then return "Setup" end
    return module.options and module.options.category or "Modules"
end

-- The sidebar's word for a module that is not running.
local function navState(module)
    if module.builtin then return "" end
    local status = module.status
    if status == "ready" then return engine:IsModuleEnabled(module.name) and "" or "off" end
    if status == "paused" then return "paused" end
    if status == "failed" then return "failed" end
    if status == "incompatible" then return "n/a" end
    return "starting"
end

local function renderNavigation(matches)
    local list = window.navList
    local groups, order = {}, { "Setup" }
    for _, category in ipairs(engine.categories) do order[#order + 1] = category end
    order[#order + 1] = "Modules"
    if searchText == "" then groups.Setup = { { overview = "home" }, { overview = "modules" } } end
    for _, module in ipairs(matches) do
        local group = moduleGroup(module)
        groups[group] = groups[group] or {}
        groups[group][#groups[group] + 1] = module
    end
    -- Modules sort by the name players see within their group, whatever order
    -- they loaded in; the Setup pages keep their own order.
    for group, entries in pairs(groups) do
        if group ~= "Setup" then
            table.sort(entries, function(a, b) return engine:ModuleTitle(a.name) < engine:ModuleTitle(b.name) end)
        end
    end
    local offset, navIndex, headingIndex, sectionIndex = 6, 0, 0, 0
    local nav, headings, sectionButtons = window.navigation, window.navHeadings, window.navSections
    -- The selected page's sections (two or more), unless a search is on.
    local page = window.page
    local sections = searchText == "" and page:IsShown() and #page.sections > 1 and page.sections or nil
    for _, group in ipairs(order) do
        local entries = groups[group]
        if entries and #entries > 0 then
            headingIndex = headingIndex + 1
            local heading = headings[headingIndex]
            if not heading then
                heading = UI.Text(list, "", "small", "muted")
                headings[headingIndex] = heading
            end
            heading:ClearAllPoints()
            heading:SetPoint("TOPLEFT", 10, -offset - 8)
            heading:SetText(group:upper())
            heading:Show()
            offset = offset + GROUP_HEIGHT
            for _, entry in ipairs(entries) do
                navIndex = navIndex + 1
                local button = nav[navIndex]
                if not button then
                    button = navigationButton(list)
                    nav[navIndex] = button
                end
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", 0, -offset)
                button:SetPoint("RIGHT", list, "RIGHT", 0, 0)
                if entry.overview then
                    button.pageName, button.view = nil, entry.overview
                    button:SetText(entry.overview == "home" and "Overview" or "Modules")
                    button.selected = selectedPage == nil and overviewView == entry.overview
                    button.unavailable = nil
                    button.state:SetText("")
                else
                    button.pageName, button.view = entry.name, nil
                    button:SetText(engine:ModuleTitle(entry.name))
                    button.selected = entry.name == selectedPage
                    -- Muted: not running (off, paused, failed or still starting).
                    button.unavailable = entry.status ~= "ready" or engine:IsModuleOff(entry)
                    button.state:SetText(navState(entry))
                end
                button:Paint()
                button:Show()
                offset = offset + NAV_HEIGHT
                if sections and button.selected and not entry.overview then
                    for index, section in ipairs(sections) do
                        sectionIndex = sectionIndex + 1
                        local sub = sectionButtons[sectionIndex]
                        if not sub then
                            sub = sectionButton(list)
                            sectionButtons[sectionIndex] = sub
                        end
                        sub:ClearAllPoints()
                        sub:SetPoint("TOPLEFT", 0, -offset)
                        sub:SetPoint("RIGHT", list, "RIGHT", 0, 0)
                        sub.sectionIndex = index
                        sub:SetText(section.label)
                        sub.selected = page.section == index
                        sub:Paint()
                        sub:Show()
                        offset = offset + SECTION_HEIGHT
                    end
                end
            end
        end
    end
    for i = navIndex + 1, #nav do nav[i]:Hide() end
    for i = headingIndex + 1, #headings do headings[i]:Hide() end
    for i = sectionIndex + 1, #sectionButtons do sectionButtons[i]:Hide() end
    list:SetHeight(math.max(1, offset + 6))
    window.navScroll:Update()
end

function engine:SelectOptionsPage(name)
    if name then
        local found = false
        for _, module in ipairs(pagesAndModules()) do
            if module.name == name then found = true; break end
        end
        if not found then
            print("AuroUI: unknown settings page " .. tostring(name) .. ".")
            return
        end
    end
    selectedPage = name
    if not name then overviewView = "home" end
    if window then
        window.page.scroll:Scroll(0)
        self:RefreshOptions()
    end
end

-- The module list (Setup > Modules): every module with its tick box.
function engine:ShowModuleList()
    selectedPage, overviewView = nil, "modules"
    if window then
        window.listScroll:Scroll(0)
        self:RefreshOptions()
    end
end

-- Shows one of the open page's sections (the sidebar's sub-entries).
function engine:ShowOptionsSection(index)
    if not window or not window.page:IsShown() then return false end
    if not self:ShowModuleSection(window.page, index) then return false end
    window.page.scroll:Scroll(0)
    self:RefreshOptions()
    return true
end

function engine:SetOptionSearch(value)
    local query = value:match("^%s*(.-)%s*$")
    if searchText == "" and query ~= "" then previousPage = selectedPage end
    if searchText ~= "" and query == "" then
        selectedPage, previousPage = previousPage, nil
    end
    searchText = query
    if window then
        window.navScroll:Scroll(0)
        window.page.scroll:Scroll(0)
        self:RefreshOptions()
    end
end

function engine:SetShowAdvancedSettings(on)
    local saved = windowSettings()
    if not saved then return end
    saved.advanced = on and true or false
    self:RefreshOptions()
end

-- Footer ---------------------------------------------------------------------------------

local function reloadReasons()
    local reasons = {}
    if engine.pendingProfile then reasons[#reasons + 1] = "switch to " .. engine.pendingProfile end
    for _, module in ipairs(engine:GetModules()) do
        if module.reloadNeeded then reasons[#reasons + 1] = engine:ModuleTitle(module.name) end
    end
    return reasons
end

local function updateFooter()
    local reasons = reloadReasons()
    local waiting = engine:CountPendingSafe()
    local status
    if #reasons > 0 then
        status = "Reload to finish: " .. table.concat(reasons, ", ") .. "."
    elseif waiting > 0 then
        status = waiting .. (waiting == 1 and " change waits" or " changes wait") .. " for combat to end."
    elseif lastChange then
        status = lastChange
    else
        status = "Changes are saved as you make them."
    end
    window.status:SetText(status)
    Skin:Text(window.status, (#reasons > 0 or waiting > 0) and "accent" or "muted")
    window.reload:SetShown(#reasons > 0)
    window.advanced:Refresh()
end

-- A line for the footer: what just happened (a module turned on, a profile made).
function engine:SetOptionsStatus(message)
    lastChange = message
    if window and window:IsShown() then updateFooter() end
end

engine:On("OptionChanged", function(name, key)
    local label = key
    local module = engine.modules[name]
    for _, setting in ipairs(module and module.options.settings or {}) do
        if setting.key == key then label = setting.label; break end
    end
    lastChange = "Saved: " .. engine:ModuleTitle(name) .. " - " .. tostring(label) .. "."
    if window and window:IsShown() then updateFooter() end
end)

-- Refresh --------------------------------------------------------------------------------

-- A module's state in words, for the overview: only what the tick box does
-- not already say (paused, failed, waiting for a reload).
local function moduleState(module)
    local status = module.status
    if status == "ready" then
        if module.reloadNeeded then return "Off after a reload", "accent" end
        return "", "muted"
    elseif status == "paused" then
        return "Paused: " .. tostring(module.conflict) .. " is loaded", "accent"
    elseif status == "failed" then
        return "Could not start", "accent"
    elseif status == "incompatible" then
        return "Not for this client", "muted"
    end
    return "Starting", "muted"
end

-- One module on the overview: the tick box turns it on or off; the rest of
-- the row (its name, what it does) opens its settings. Quick actions live on
-- the module's own page.
local function paintRow(row)
    local lit = row.open.hovered and row.open:IsEnabled()
    row.open.hover:SetShown(lit and true or false)
    Skin:Text(row.name, lit and "accent" or (row.running and "text" or "muted"))
    Skin:Vertex(row.chevron, lit and "accent" or "muted")
end

local function moduleRow(index)
    local row = CreateFrame("Frame", nil, window.list)
    row:SetHeight(ROW_HEIGHT)
    row.switch = UI.Toggle(row, "", function()
        return row.module ~= nil and engine:IsModuleEnabled(row.module.name)
    end, function(on)
        if row.module and row.module.status == "ready" then
            engine:ToggleModuleFromOptions(row.module.name, on)
            engine:RefreshOptions()
        end
    end)
    row.switch:SetPoint("TOPLEFT", 0, -4)
    row.switch:SetWidth(22)
    UI.Tooltip(row.switch, "Turn on or off", "Its settings are kept either way.")
    row.open = CreateFrame("Button", nil, row)
    row.open:SetPoint("TOPLEFT", 24, 0)
    row.open:SetPoint("BOTTOMRIGHT", 0, 2)
    row.open.hover = row.open:CreateTexture(nil, "BACKGROUND")
    row.open.hover:SetAllPoints()
    Skin:Texture(row.open.hover, "hover")
    row.open.hover:Hide()
    row.chevron = UI.Glyph(row.open, "chevron_right", 14, "muted")
    row.chevron:SetPoint("RIGHT", -6, 0)
    row.state = UI.Text(row.open, "", "body", "muted")
    row.state:SetPoint("RIGHT", row.chevron, "LEFT", -6, 0)
    row.state:SetWordWrap(false)
    row.name = UI.Text(row.open, "", "label")
    row.name:SetPoint("TOPLEFT", 6, -8)
    row.name:SetPoint("RIGHT", row.state, "LEFT", -8, 0)
    row.name:SetWordWrap(false)
    row.description = UI.Text(row.open, "", "body", "muted")
    row.description:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
    row.description:SetPoint("RIGHT", row.state, "LEFT", -8, 0)
    row.description:SetWordWrap(false)
    row.open:SetScript("OnEnter", function(self) self.hovered = true; paintRow(row) end)
    row.open:SetScript("OnLeave", function(self) self.hovered = nil; paintRow(row) end)
    row.open:SetScript("OnClick", function(self)
        if self:IsEnabled() and row.module then engine:SelectOptionsPage(row.module.name) end
    end)
    window.rows[index] = row
    return row
end

-- The overview lists the modules as the sidebar does: by category, then by
-- the name players see.
local function overviewGroups(modules)
    local groups = {}
    for _, module in ipairs(modules) do
        local group = moduleGroup(module)
        groups[group] = groups[group] or {}
        table.insert(groups[group], module)
    end
    local order, list = {}, {}
    for _, category in ipairs(engine.categories) do order[#order + 1] = category end
    order[#order + 1] = "Modules"
    for _, group in ipairs(order) do
        local entries = groups[group]
        if entries then
            table.sort(entries, function(a, b) return engine:ModuleTitle(a.name) < engine:ModuleTitle(b.name) end)
            list[#list + 1] = { label = group, modules = entries }
        end
    end
    return list
end

local function refreshOverview()
    window.fitSplash()
    local ready = engine.ace ~= nil
    window.profile:SetText(ready and ("Profile: " .. engine.profileName) or "Settings unavailable")
    local pending = ready and engine.pendingProfile
    local dual = ready and engine:GetDualSpec().enabled
    window.pending:SetText(pending and ("Reload to switch to " .. pending .. ".")
        or (dual and "Dual spec: the profile follows your talent group.") or "")
    window.manageProfiles:SetEnabled(ready)
    local modules = engine:GetModules()
    window.empty:SetText(#modules == 0 and "No modules installed." or "")
    local offset, index, headingIndex = 0, 0, 0
    for _, group in ipairs(overviewGroups(modules)) do
        headingIndex = headingIndex + 1
        local heading = window.overviewHeadings[headingIndex]
        if not heading then
            heading = UI.Text(window.list, "", "small", "muted")
            window.overviewHeadings[headingIndex] = heading
        end
        heading:ClearAllPoints()
        heading:SetPoint("TOPLEFT", 0, -offset - (headingIndex > 1 and 10 or 2))
        heading:SetText(group.label:upper())
        heading:Show()
        offset = offset + GROUP_HEIGHT + (headingIndex > 1 and 8 or 0)
        for _, module in ipairs(group.modules) do
            index = index + 1
            local row = window.rows[index] or moduleRow(index)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -offset)
            row:SetPoint("RIGHT", window.list, "RIGHT")
            row.module = module
            local isReady = module.status == "ready"
            row.running = isReady and not engine:IsModuleOff(module)
            row.name:SetText(engine:ModuleTitle(module.name))
            row.switch:SetEnabled(isReady)
            row.switch:Refresh()
            local state, role = moduleState(module)
            row.state:SetText(state)
            Skin:Text(row.state, role)
            row.description:SetText(module.options and module.options.description or "")
            row.open:SetEnabled(isReady)
            paintRow(row)
            row:Show()
            offset = offset + ROW_HEIGHT
        end
    end
    for i = index + 1, #window.rows do window.rows[i]:Hide() end
    for i = headingIndex + 1, #window.overviewHeadings do window.overviewHeadings[i]:Hide() end
    window.list:SetHeight(math.max(1, offset))
    window.listScroll:Update()
end

-- Settings greyed in combat (Blizzard's settings, the UI scale) change when
-- combat starts and ends; an open window shows that at once.
local combatWatch = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    pcall(combatWatch.RegisterEvent, combatWatch, event)
end
combatWatch:SetScript("OnEvent", function()
    if window and window:IsShown() then engine:RefreshOptions() end
end)

function engine:RefreshOptions()
    if not window then return end
    if self.settings then
        for _, page in ipairs(pages) do
            local settings = page.build()
            self:ValidateSettings(settings)
            page.options.settings = settings
        end
    end
    local matches, filtered = {}, {}
    for _, module in ipairs(pagesAndModules()) do
        local settings, matched = self:FindModuleSettings(module, searchText)
        if matched then
            matches[#matches + 1] = module
            filtered[module.name] = settings
        end
    end
    local selected
    for _, module in ipairs(matches) do
        if module.name == selectedPage then selected = module; break end
    end
    if searchText ~= "" and not selected and #matches > 0 then
        selected = matches[1]
        selectedPage = selected.name
    end
    if not selected then selectedPage = nil end
    local crumb = selected and engine:ModuleTitle(selected.name) or (searchText ~= "" and "Search" or (overviewView == "modules" and "Modules" or "Overview"))
    if selected then
        window.noResults:Hide()
        window.overview:Hide()
        self:RefreshModuleOptions(window.page, selected, filtered[selected.name])
        window.page:Show()
        local section = window.page.section and window.page.sections[window.page.section]
        if section then crumb = crumb .. " > " .. section.label end
    elseif searchText ~= "" then
        window.page:Hide()
        window.overview:Hide()
        window.noResults:SetText("No settings match '" .. searchText .. "'.")
        window.noResults:Show()
    else
        window.page:Hide()
        window.noResults:Hide()
        window.overview:Show()
        window.splash:SetShown(overviewView == "home")
        window.moduleList:SetShown(overviewView == "modules")
    end
    window.crumb:SetText(crumb)
    -- After the page: the sidebar lists the sections the page just laid out.
    renderNavigation(matches)
    refreshOverview()
    updateFooter()
end

-- Window ---------------------------------------------------------------------------------

local function savePosition(frame)
    local saved = windowSettings()
    if not saved then return end
    local left, top = frame:GetLeft(), frame:GetTop()
    if type(left) == "number" and type(top) == "number" then
        saved.left, saved.top = math.floor(left + 0.5), math.floor(top + 0.5)
    end
    saved.width = math.floor(frame:GetWidth() + 0.5)
    saved.height = math.floor(frame:GetHeight() + 0.5)
end

local function restorePosition(frame)
    local saved = windowSettings() or {}
    local width = math.max(MIN_WIDTH, tonumber(saved.width) or 860)
    local height = math.max(MIN_HEIGHT, tonumber(saved.height) or 600)
    frame:SetSize(width, height)
    frame:ClearAllPoints()
    if type(saved.left) == "number" and type(saved.top) == "number" then
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.left, saved.top)
    else
        frame:SetPoint("CENTER")
    end
end

-- The splash's wordmark: its height and the gap above it, each with the least
-- a short window shrinks it to.
local LANDING_LOGO, LANDING_LOGO_MIN = 128, 64
local LANDING_TOP, LANDING_TOP_MIN = 36, 8
-- Everything under the wordmark but the text itself: the gaps, the buttons, and the profile and pending lines.
local LANDING_REST = 14 + 10 + 19 + 4 + 22 + 24 + 14 + 14 + 6 + 14
local LANDING_TEXT = "A set of modules that each restyle one part of the interface. Choose the ones you want, "
    .. "or pick a page on the left."
local LANDING_WHY = "AuroUI takes its name and crest from the aurochs (Bos primigenius), the massive, untamed wild ox "
    .. "that stood for ages as the primal ancestor of modern cattle.\n\n"
    .. "For us, it's also a tribute to the Tauren - Azeroth's purest, most steadfast souls, rooted in tradition, "
    .. "endurance, and harmony rather than fleeting spectacle. Like the great beast on our shield, AuroUI strips "
    .. "away bloated clutter to give you a clean, unyielding foundation you can set once and carry for life."

local function landingText(splash, text, role)
    local label = UI.Text(splash, text, "body", role)
    label:SetWidth(460)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(true)
    label:SetSpacing(4)
    return label
end

-- Gives the wordmark the room the text leaves, so the buttons and the profile
-- line stay above the footer in a short window.
local function fitSplash(frame)
    local room = frame.splash:GetHeight() - LANDING_REST
    for _, label in ipairs({ frame.landingTitle, frame.landingText, frame.landingWhyTitle, frame.landingWhy }) do
        room = room - label:GetStringHeight()
    end
    local top = math.max(LANDING_TOP_MIN, math.min(LANDING_TOP, room - LANDING_LOGO))
    local height = math.max(LANDING_LOGO_MIN, math.min(LANDING_LOGO, room - top))
    frame.landingLogo:SetSize(height * engine.Theme.WORDMARK_WIDTH / 128, height)
    frame.landingLogo:SetPoint("TOP", 0, -top)
end

-- The splash: AuroUI's wordmark, a welcome, what AuroUI is, "Why Auro?" (the
-- story of the name), then the way on (modules, all on, profiles), centred.
local function createSplash(frame, overview)
    local splash = CreateFrame("Frame", nil, overview)
    splash:SetAllPoints(overview)
    local Theme = engine.Theme
    frame.landingLogo = splash:CreateTexture(nil, "ARTWORK")
    frame.landingLogo:SetTexture(Theme.WORDMARK)
    frame.landingLogo:SetTexCoord(0, Theme.WORDMARK_WIDTH / 512, 0, 1)
    local title = UI.Text(splash, "Welcome", "title", "accent")
    title:SetPoint("TOP", frame.landingLogo, "BOTTOM", 0, -14)
    frame.landingTitle = title
    frame.landingText = landingText(splash, LANDING_TEXT)
    frame.landingText:SetPoint("TOP", title, "BOTTOM", 0, -10)
    frame.landingWhyTitle = landingText(splash, "Why Auro?", "accent")
    frame.landingWhyTitle:SetPoint("TOP", frame.landingText, "BOTTOM", 0, -19)
    frame.landingWhy = landingText(splash, LANDING_WHY)
    frame.landingWhy:SetPoint("TOP", frame.landingWhyTitle, "BOTTOM", 0, -4)
    -- The way on: the module list, the whole suite on in one click, and the
    -- Profiles page (new, copy, delete, share).
    frame.allOn = UI.Button(splash, "Turn all on", 120, 24, function()
        local changed = engine:SetAllModulesEnabled(true)
        engine:SetOptionsStatus(changed == 0 and "Every module is already on."
            or ("Turned on " .. changed .. " module(s)."))
    end)
    frame.allOn:SetPoint("TOP", frame.landingWhy, "BOTTOM", 0, -22)
    frame.chooseModules = UI.Button(splash, "Choose modules", 130, 24, function() engine:ShowModuleList() end)
    frame.chooseModules:SetPoint("RIGHT", frame.allOn, "LEFT", -8, 0)
    frame.manageProfiles = UI.Button(splash, "Manage profiles", 130, 24, function()
        engine:SelectOptionsPage("Profiles")
    end)
    frame.manageProfiles:SetPoint("LEFT", frame.allOn, "RIGHT", 8, 0)
    frame.profile = UI.Text(splash, "", "label", "muted")
    frame.profile:SetPoint("TOP", frame.allOn, "BOTTOM", 0, -14)
    frame.profile:SetWordWrap(false)
    frame.pending = UI.Text(splash, "", "body", "muted")
    frame.pending:SetPoint("TOP", frame.profile, "BOTTOM", 0, -6)
    frame.splash = splash
    frame.fitSplash = function() fitSplash(frame) end
    splash:SetScript("OnSizeChanged", frame.fitSplash)
    frame.fitSplash()
end

-- The module list, its own page under Overview.
local function createModuleList(frame, overview)
    local pane = CreateFrame("Frame", nil, overview)
    pane:SetAllPoints(overview)
    local heading = UI.Header(pane, "Modules")
    heading:SetPoint("TOPLEFT")
    heading:SetPoint("RIGHT")
    local hint = UI.Text(pane, "Tick a module to turn it on, and click its name for its settings. "
        .. "Settings are kept either way.", "body", "muted")
    hint:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -6)
    hint:SetPoint("RIGHT")
    local scroll = UI.ScrollArea(pane)
    scroll:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -10)
    scroll:SetPoint("BOTTOMRIGHT")
    frame.listScroll = scroll
    frame.list = scroll.content
    frame.rows, frame.overviewHeadings = {}, {}
    frame.empty = UI.Text(frame.list, "", "body", "muted")
    frame.empty:SetPoint("TOPLEFT", 0, -6)
    frame.moduleList = pane
end

local function createOverview(frame)
    local overview = CreateFrame("Frame", nil, frame)
    createSplash(frame, overview)
    createModuleList(frame, overview)
    return overview
end

local function hairline(parent, horizontal)
    local line = parent:CreateTexture(nil, "ARTWORK")
    if horizontal then line:SetHeight(engine.Pixel:Px(1, parent)) else line:SetWidth(engine.Pixel:Px(1, parent)) end
    Skin:Texture(line, "border")
    return line
end

local function createWindow()
    local frame = CreateFrame("Frame", "AuroEngineOptions", UIParent)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT)
    elseif frame.SetMinResize then
        frame:SetMinResize(MIN_WIDTH, MIN_HEIGHT)
    end
    frame:EnableMouse(true)
    frame:Hide()
    Skin:Flat(frame, "opaque", "border")
    Skin:Shadow(frame)
    restorePosition(frame)

    -- Title bar: drag handle, title, version, where you are, minimise, close.
    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(TITLE_HEIGHT)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() frame:StartMoving() end)
    bar:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        savePosition(frame)
    end)
    Skin:Flat(bar, "panel", "panel")
    local barLine = hairline(bar, true)
    barLine:SetPoint("BOTTOMLEFT")
    barLine:SetPoint("BOTTOMRIGHT")
    -- AuroUI's icon, the gold bull badge (Theme.lua).
    frame.logo = bar:CreateTexture(nil, "ARTWORK")
    frame.logo:SetTexture(engine.Theme.ICON)
    frame.logo:SetSize(TITLE_HEIGHT - 8, TITLE_HEIGHT - 8)
    frame.logo:SetPoint("LEFT", 8, 0)
    frame.title = UI.Text(bar, "AuroUI", "title", "accent")
    frame.title:SetPoint("LEFT", frame.logo, "RIGHT", 6, 0)
    frame.version = UI.Text(bar, engine.version and ("v" .. engine.version) or "", "label", "muted")
    frame.version:SetPoint("LEFT", frame.title, "RIGHT", 8, 0)
    frame.crumb = UI.Text(bar, "", "label", "muted")
    frame.crumb:SetPoint("LEFT", frame.version, "RIGHT", 16, 0)
    frame.crumb:SetWordWrap(false)
    frame.close = UI.CloseButton(bar, TITLE_HEIGHT - 6, function() frame:Hide() end)
    frame.close:SetPoint("RIGHT", -3, 0)
    frame.minimise = UI.Button(bar, "-", TITLE_HEIGHT - 6, TITLE_HEIGHT - 6, function() engine:MinimiseOptions() end)
    frame.minimise:SetPoint("RIGHT", frame.close, "LEFT", -4, 0)
    UI.Tooltip(frame.minimise, "Minimise", "Tuck the settings away; click the restore bar to come back.")
    frame.crumb:SetPoint("RIGHT", frame.minimise, "LEFT", -8, 0)

    -- Sidebar: search, then pages grouped by category.
    local side = CreateFrame("Frame", nil, frame)
    side:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(SIDEBAR_WIDTH)
    Skin:Flat(side, "panel", "panel")
    local sideLine = hairline(side, false)
    sideLine:SetPoint("TOPRIGHT")
    sideLine:SetPoint("BOTTOMRIGHT")
    frame.search = UI.SearchBox(side, SIDEBAR_WIDTH - 20, 24, "Search settings")
    frame.search:SetPoint("TOPLEFT", 10, -10)
    frame.search:SetMaxLetters(80)
    frame.search:HookScript("OnTextChanged", function(self) engine:SetOptionSearch(self:GetText()) end)
    frame.search:SetScript("OnEscapePressed", function(self)
        if self:GetText() ~= "" then self:SetText("") else self:ClearFocus() end
    end)
    UI.Tooltip(frame.search, "Search settings",
        "Any part of a setting name, description, heading or module. Escape clears the search.")
    frame.navScroll = UI.ScrollArea(side)
    frame.navScroll:SetPoint("TOPLEFT", frame.search, "BOTTOMLEFT", -10, -6)
    frame.navScroll:SetPoint("BOTTOMRIGHT", -1, 0)
    frame.navList = frame.navScroll.content
    frame.navigation, frame.navHeadings, frame.navSections = {}, {}, {}

    -- Footer: status, advanced toggle, Reload UI.
    local footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT")
    footer:SetPoint("BOTTOMRIGHT", -1, 1)
    footer:SetHeight(FOOTER_HEIGHT)
    Skin:Flat(footer, "panel", "panel")
    local footerLine = hairline(footer, true)
    footerLine:SetPoint("TOPLEFT")
    footerLine:SetPoint("TOPRIGHT")
    frame.reload = UI.Button(footer, "Reload UI", 96, 22, function() ReloadUI() end)
    frame.reload:SetPoint("RIGHT", -24, 0)
    frame.advanced = UI.Toggle(footer, "Show advanced settings", function() return engine:ShowsAdvancedSettings() end,
        function(on) engine:SetShowAdvancedSettings(on) end)
    frame.advanced:SetWidth(180)
    frame.advanced:SetPoint("RIGHT", frame.reload, "LEFT", -12, 0)
    frame.status = UI.Text(footer, "", "body", "muted")
    frame.status:SetPoint("LEFT", PAD, 0)
    frame.status:SetPoint("RIGHT", frame.advanced, "LEFT", -12, 0)
    frame.status:SetWordWrap(false)
    frame.footer = footer

    -- Content.
    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", side, "TOPRIGHT", PAD + 4, -PAD)
    content:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -PAD, PAD - 4)
    frame.content = content
    -- The Aurochs theme's faint bull, behind every page.
    frame.backdrop = engine.Theme:AddBackdrop(content)
    frame.overview = createOverview(frame)
    frame.overview:SetAllPoints(content)
    frame.page = engine:CreateModuleOptions(frame)
    frame.page:SetAllPoints(content)
    frame.noResults = UI.Text(frame, "", "label", "muted")
    frame.noResults:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -6)
    frame.noResults:SetPoint("RIGHT", content, "RIGHT")
    frame.noResults:Hide()

    frame.grip = UI.ResizeGrip(frame, function() savePosition(frame) end)
    frame:SetScript("OnShow", function() engine:RefreshOptions() end)
    frame:SetScript("OnHide", function()
        UI.CloseChoices()
        GameTooltip:Hide()
    end)
    engine.Pixel:RegisterWindow(frame)
    UISpecialFrames[#UISpecialFrames + 1] = "AuroEngineOptions"
    return frame
end

function engine:MinimiseOptions()
    if not window or not window:IsShown() then return end
    if not restoreBar then
        restoreBar = UI.Button(UIParent, "AuroUI - restore settings", 220, TITLE_HEIGHT, function()
            engine:RestoreOptions()
        end)
        restoreBar:SetFrameStrata("DIALOG")
        restoreBar:SetClampedToScreen(true)
        restoreBar:SetMovable(true)
        restoreBar:RegisterForDrag("LeftButton")
        restoreBar:SetScript("OnDragStart", function(self) self:StartMoving() end)
        restoreBar:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        UI.Tooltip(restoreBar, "Restore settings", "Click to bring the settings back. Drag to move this bar.")
        restoreBar:SetPoint("TOPLEFT", window, "TOPLEFT")
        self.restoreBar = restoreBar
    end
    window:Hide()
    restoreBar:Show()
end

function engine:RestoreOptions()
    if restoreBar then restoreBar:Hide() end
    if window then window:Show() end
end

-- /auro and the minimap button: the window opens on the landing (the
-- Overview), or closes when it is open.
function engine:ToggleOptionsHome()
    if not (window and window:IsShown()) and not (restoreBar and restoreBar:IsShown()) then
        self:SelectOptionsPage(nil)
    end
    self:ToggleOptions()
end

-- Shows or hides the window; open = true only shows it.
function engine:ToggleOptions(open)
    if not self.ace then
        print("AuroUI: settings are not available. Type /auro db for details.")
        return
    end
    if restoreBar and restoreBar:IsShown() then self:RestoreOptions(); return end
    if not window then window = createWindow() end
    if window:IsShown() and not open then window:Hide() else window:Show() end
end

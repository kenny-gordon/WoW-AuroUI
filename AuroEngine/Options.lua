-- The /auro settings window, in EverSuit's design: a title bar, a sidebar
-- grouped by category with search, the page, and a footer with the latest
-- change, work waiting for combat, Reload UI when needed, and the advanced
-- toggle. It is resizable, remembers its size and position per account, fits
-- small screens, and minimises to a restore bar. Every control is an AuroUI
-- control (Widgets.lua); no Blizzard templates.
local _, engine = ...
local UI, Skin = engine.UI, engine.Skin
local window, restoreBar
local selectedPage
local searchText = ""
local previousPage
local lastChange

local MIN_WIDTH, MIN_HEIGHT = 720, 480
local TITLE_HEIGHT, SIDEBAR_WIDTH, FOOTER_HEIGHT, PAD = 32, 200, 30, 16
local NAV_HEIGHT, GROUP_HEIGHT = 24, 26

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
      options = { description = "Colors, surfaces and the font shared by every AuroUI module.", settings = {} },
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

local function confirm(which, text, accept)
    StaticPopupDialogs[which] = {
        text = text,
        button1 = YES or "Yes",
        button2 = CANCEL or "Cancel",
        OnAccept = function(_, data)
            local ok, err = accept()
            local message = ok and data.success or err
            if data.onResult then data.onResult(message) else print("AuroUI: " .. message) end
            engine:RefreshOptions()
        end,
        OnCancel = function(_, data)
            if data.onResult then data.onResult("Cancelled.") end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
end

function engine:RequestDeleteProfile(name, onResult)
    local allowed, references = self:CanDeleteProfile(name)
    if not allowed then return nil, references end
    local text = "Delete the AuroUI profile '%s'? This cannot be undone."
    if #references > 0 then
        text = text .. "\n\nThese will switch to Default: " .. table.concat(references, ", ") .. "."
    end
    confirm("AUROUI_DELETE_PROFILE", text, function() return engine:DeleteProfile(name) end)
    if not StaticPopup_Show("AUROUI_DELETE_PROFILE", name, nil,
        { onResult = onResult, success = "Profile deleted: " .. name .. "." }) then
        return nil, "Could not show the profile deletion confirmation."
    end
    return true
end

function engine:RequestResetProfile(onResult)
    if not self.ace then return nil, "AuroUI settings are not available." end
    confirm("AUROUI_RESET_PROFILE", "Reset every AuroUI setting in the profile '%s' to its default?",
        function() return engine:ResetProfile() end)
    if not StaticPopup_Show("AUROUI_RESET_PROFILE", self.profileName, nil,
        { onResult = onResult, success = "Profile " .. self.profileName .. " reset to defaults." }) then
        return nil, "Could not show the reset confirmation."
    end
    return true
end

-- Sidebar --------------------------------------------------------------------------------

local function moduleIcon(name)
    local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if type(getMetadata) ~= "function" then return end
    local ok, icon = pcall(getMetadata, name, "IconTexture")
    if ok and type(icon) == "string" and icon ~= "" then return icon end
end

local function navigationButton(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetHeight(NAV_HEIGHT)
    button.marker = button:CreateTexture(nil, "ARTWORK")
    button.marker:SetPoint("TOPLEFT")
    button.marker:SetPoint("BOTTOMLEFT")
    button.marker:SetWidth(engine.Pixel:Px(2, button))
    Skin:Texture(button.marker, "accent")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(16, 16)
    button.icon:SetPoint("LEFT", 10, 0)
    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button.label = UI.Text(button, "", "label")
    button.label:SetPoint("LEFT", 10, 0)
    button.label:SetPoint("RIGHT", -6, 0)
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
    button:SetScript("OnClick", function(self) engine:SelectOptionsPage(self.pageName) end)
    return button
end

local function moduleGroup(module)
    if module.builtin then return "Setup" end
    return module.options and module.options.category or "Modules"
end

local function renderNavigation(matches)
    local list = window.navList
    local groups, order = {}, { "Setup" }
    for _, category in ipairs(engine.categories) do order[#order + 1] = category end
    order[#order + 1] = "Modules"
    if searchText == "" then groups.Setup = { { overview = true } } end
    for _, module in ipairs(matches) do
        local group = moduleGroup(module)
        groups[group] = groups[group] or {}
        groups[group][#groups[group] + 1] = module
    end
    local offset, navIndex, headingIndex = 6, 0, 0
    local nav, headings = window.navigation, window.navHeadings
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
                    button.pageName = nil
                    button:SetText("Overview")
                    button.selected = selectedPage == nil
                    button.unavailable = nil
                else
                    button.pageName = entry.name
                    button:SetText(entry.name)
                    button.selected = entry.name == selectedPage
                    button.unavailable = entry.status ~= "ready"
                end
                local icon = not entry.overview and not entry.builtin and moduleIcon(entry.name)
                button.icon:SetShown(icon and true or false)
                if icon then button.icon:SetTexture(icon) end
                button.label:SetPoint("LEFT", icon and 32 or 10, 0)
                button:Paint()
                button:Show()
                offset = offset + NAV_HEIGHT
            end
        end
    end
    for i = navIndex + 1, #nav do nav[i]:Hide() end
    for i = headingIndex + 1, #headings do headings[i]:Hide() end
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
    if window then
        window.page.scroll:Scroll(0)
        self:RefreshOptions()
    end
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
        if module.reloadNeeded then reasons[#reasons + 1] = module.name end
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

engine:On("OptionChanged", function(name, key)
    local label = key
    local module = engine.modules[name]
    for _, setting in ipairs(module and module.options.settings or {}) do
        if setting.key == key then label = setting.label; break end
    end
    lastChange = "Saved: " .. name .. " - " .. tostring(label) .. "."
    if window and window:IsShown() then updateFooter() end
end)

-- Refresh --------------------------------------------------------------------------------

local function moduleRow(index)
    local row = CreateFrame("Frame", nil, window.list)
    row:SetHeight(30)
    row.label = UI.Text(row, "", "label")
    row.label:SetPoint("LEFT")
    row.label:SetWidth(210)
    row.label:SetWordWrap(false)
    row.buttons = {}
    for slot = 1, 3 do
        local control = UI.Button(row, "", 76, 22, function()
            local current = row.module
            local option = current and current.status == "ready" and current.options
                and current.options.controls and current.options.controls[slot]
            if option then
                option.action()
                engine:RefreshOptions()
            end
        end)
        control:SetPoint("LEFT", 216 + (slot - 1) * 82, 0)
        row.buttons[slot] = control
    end
    window.rows[index] = row
    return row
end

local function refreshOverview()
    local ready = engine.ace ~= nil
    window.profile:SetText(ready and ("Active profile: " .. engine.profileName) or "Settings unavailable")
    local pending = ready and engine.pendingProfile
    local dual = ready and engine:GetDualSpec().enabled
    window.pending:SetText(pending and ("Reload to switch to " .. pending .. ".")
        or (dual and "Dual spec: the profile follows your talent group.") or "")
    window.profiles:SetText("Profiles: " .. (ready and table.concat(engine:GetProfiles(), ", ") or ""))
    local modules = engine:GetModules()
    window.empty:SetText(#modules == 0 and "No modules installed." or "")
    for index, module in ipairs(modules) do
        local row = window.rows[index] or moduleRow(index)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(index - 1) * 30)
        row:SetPoint("RIGHT", window.list, "RIGHT")
        row.module = module
        row.label:SetText(module.name .. " - " .. module.status
            .. (module.conflict and (" (" .. module.conflict .. ")") or ""))
        Skin:Text(row.label, module.status == "ready" and "text" or "muted")
        local controls = module.status == "ready" and module.options and module.options.controls or {}
        for i, control in ipairs(row.buttons) do
            local option = controls[i]
            if option then
                control:SetText(option.label())
                control:Show()
            else
                control:Hide()
            end
        end
        row:Show()
    end
    for i = #modules + 1, #window.rows do window.rows[i]:Hide() end
    window.list:SetHeight(math.max(1, #modules * 30))
    window.listScroll:Update()
end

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
    renderNavigation(matches)
    window.crumb:SetText(selected and selected.name or (searchText ~= "" and "Search" or "Overview"))
    if selected then
        window.noResults:Hide()
        window.overview:Hide()
        self:RefreshModuleOptions(window.page, selected, filtered[selected.name])
        window.page:Show()
    elseif searchText ~= "" then
        window.page:Hide()
        window.overview:Hide()
        window.noResults:SetText("No settings match '" .. searchText .. "'.")
        window.noResults:Show()
    else
        window.page:Hide()
        window.noResults:Hide()
        window.overview:Show()
    end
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

local function createOverview(frame)
    local overview = CreateFrame("Frame", nil, frame)
    local title = UI.Text(overview, "Overview", "title", "accent")
    title:SetPoint("TOPLEFT")
    frame.profile = UI.Text(overview, "", "label")
    frame.profile:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -14)
    frame.pending = UI.Text(overview, "", "body", "muted")
    frame.pending:SetPoint("TOPLEFT", frame.profile, "BOTTOMLEFT", 0, -6)
    frame.profiles = UI.Text(overview, "", "body", "muted")
    frame.profiles:SetPoint("TOPLEFT", frame.pending, "BOTTOMLEFT", 0, -6)
    frame.profiles:SetPoint("RIGHT")
    frame.profiles:SetWordWrap(false)

    local input = UI.EditBox(overview, 200, 24, "Profile name")
    input:SetMaxLetters(50)
    input:SetPoint("TOPLEFT", frame.profiles, "BOTTOMLEFT", 0, -12)
    frame.profileInput = input
    local status = UI.Text(overview, "", "body", "muted")
    status:SetPoint("TOPLEFT", input, "BOTTOMLEFT", 0, -8)
    status:SetPoint("RIGHT")
    frame.profileStatus = status
    local function act(label, run)
        return UI.Button(overview, label, 72, 24, function()
            status:SetText(run(input:GetText()))
            input:ClearFocus()
            engine:RefreshOptions()
        end)
    end
    frame.profileButtons = {
        new = act("New", function(name)
            local ok, failure = engine:CreateProfile(name)
            return ok and "Profile created and in use." or failure
        end),
        use = act("Use", function(name)
            local ok, failure = engine:SetProfile(name)
            return ok and (engine.pendingProfile and "Reload to apply." or "Profile in use.") or failure
        end),
        copy = act("Copy", function(name)
            local ok, failure = engine:CreateProfile(name, true)
            return ok and "Current settings copied into the new profile, now in use." or failure
        end),
        delete = act("Delete", function(name)
            local ok, failure = engine:RequestDeleteProfile(name, function(message) status:SetText(message) end)
            return ok and "Confirm deletion in the dialog." or failure
        end),
    }
    local previous = input
    for _, key in ipairs({ "new", "use", "copy", "delete" }) do
        frame.profileButtons[key]:SetPoint("LEFT", previous, "RIGHT", 8, 0)
        previous = frame.profileButtons[key]
    end
    local hint = UI.Text(overview, "Enter a name. Copy makes a new profile from the current settings."
        .. " More on the Profiles page.", "body", "muted")
    hint:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -6)
    hint:SetPoint("RIGHT")

    local heading = UI.Header(overview, "Installed modules")
    heading:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -8)
    heading:SetPoint("RIGHT")
    local scroll = UI.ScrollArea(overview)
    scroll:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -8)
    scroll:SetPoint("BOTTOMRIGHT")
    frame.listScroll = scroll
    frame.list = scroll.content
    frame.rows = {}
    frame.empty = UI.Text(frame.list, "", "body", "muted")
    frame.empty:SetPoint("TOPLEFT", 0, -6)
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
    frame.title = UI.Text(bar, "AuroUI", "title", "accent")
    frame.title:SetPoint("LEFT", 12, 0)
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
    frame.navigation, frame.navHeadings = {}, {}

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

function engine:ToggleOptions()
    if not self.ace then
        print("AuroUI: settings are not available. Type /auro db for details.")
        return
    end
    if restoreBar and restoreBar:IsShown() then self:RestoreOptions(); return end
    if not window then window = createWindow() end
    if window:IsShown() then window:Hide() else window:Show() end
end

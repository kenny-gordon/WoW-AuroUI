local _, engine = ...
local window
local selectedPage
local searchText = ""
local previousPage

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
      options = { description = "Colors and surfaces shared by every AuroUI module.", settings = {} },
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

local function confirm(which, text, accept, onResult)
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

local function label(parent, template, x, y)
    local text = parent:CreateFontString(nil, "ARTWORK", template)
    text:SetPoint("TOPLEFT", x, y)
    text:SetJustifyH("LEFT")
    return text
end

local function button(parent, text, x, action)
    local control = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    control:SetSize(85, 22)
    control:SetPoint("TOPLEFT", x, -108)
    control:SetText(text)
    control:SetScript("OnClick", action)
    return control
end

local function moduleRow(parent, index)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(360, 28)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * 28)
    row.label = label(row, "GameFontHighlightSmall", 0, -7)
    row.label:SetWidth(150)
    row.buttons = {}
    for i = 1, 3 do
        local control = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        control:SetSize(62, 22)
        control:SetPoint("TOPLEFT", 154 + (i - 1) * 66, -3)
        local slot = i
        control:SetScript("OnClick", function()
            local module = row.module
            local option = module and module.status == "ready" and module.options
                and module.options.controls and module.options.controls[slot]
            if option then
                option.action()
                engine:RefreshOptions()
            end
        end)
        row.buttons[i] = control
    end
    return row
end

local function navigationButton(parent, index)
    local control = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    control:SetSize(160, 24)
    control:SetPoint("TOPLEFT", 0, -(index - 1) * 28)
    control:SetScript("OnClick", function(self) engine:SelectOptionsPage(self.pageName) end)
    return control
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
        window.page.scroll:SetVerticalScroll(0)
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
        window.navScroll:SetVerticalScroll(0)
        window.page.scroll:SetVerticalScroll(0)
        self:RefreshOptions()
    end
end

function engine:RefreshOptions()
    if not window then return end
    local ready = self.ace ~= nil
    window.profile:SetText(ready and ("Active profile: " .. self.profileName) or "Settings unavailable")
    local pending = ready and self.pendingProfile
    local dual = ready and self:GetDualSpec().enabled
    window.pending:SetText(pending and ("Reload to switch to " .. pending .. ".")
        or (dual and "Dual spec: the profile follows your talent group.") or "")
    window.profiles:SetText("Profiles: " .. (ready and table.concat(self:GetProfiles(), ", ") or ""))
    local modules = self:GetModules()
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
    local nav = window.navigation
    nav[1]:SetText((selectedPage and "" or "> ") .. "Overview")
    nav[1].pageName = nil
    if searchText == "" then nav[1]:Show() else nav[1]:Hide() end
    for i, module in ipairs(matches) do
        local control = nav[i + 1]
        if not control then
            control = navigationButton(window.navList, i + 1)
            nav[i + 1] = control
        end
        control:ClearAllPoints()
        control:SetPoint("TOPLEFT", 0, -(i - (searchText ~= "" and 1 or 0)) * 28)
        control.pageName = module.name
        control:SetText((module.name == selectedPage and "> " or "") .. module.name)
        control:Show()
    end
    for i = #matches + 2, #nav do nav[i]:Hide() end
    window.navList:SetHeight(math.max(1, (#matches + (searchText == "" and 1 or 0)) * 28))
    if selected then
        window.noResults:Hide()
        window.overview:Hide()
        self:RefreshModuleOptions(window.page, selected, filtered[selected.name])
        window.page:Show()
    elseif searchText ~= "" then
        selectedPage = nil
        window.page:Hide()
        window.overview:Hide()
        window.noResults:SetText("No settings match '" .. searchText .. "'.")
        window.noResults:Show()
    else
        selectedPage = nil
        window.page:Hide()
        window.noResults:Hide()
        window.overview:Show()
    end
    window.empty:SetText(#modules == 0 and "No modules installed." or "")
    for index, module in ipairs(modules) do
        local row = window.rows[index]
        if not row then
            row = moduleRow(window.list, index)
            window.rows[index] = row
        end
        row.module = module
        row.label:SetText(module.name .. " - " .. module.status
            .. (module.conflict and (" (" .. module.conflict .. ")") or "")
        )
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
    window.list:SetHeight(math.max(1, #modules * 28))
end

local function createWindow()
    local frame = CreateFrame("Frame", "AuroEngineOptions", UIParent, "BackdropTemplate")
    frame:SetSize(820, 550)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    engine.Skin:Flat(frame, "opaque", "line")
    CreateFrame("Button", nil, frame, "UIPanelCloseButton"):SetPoint("TOPRIGHT", -2, -2)
    local title = label(frame, "GameFontNormalLarge", 18, -16)
    title:SetText("AuroUI")
    engine.Skin:Text(title, "accent")
    local searchLabel = label(frame, "GameFontHighlightSmall", 18, -44)
    searchLabel:SetText("Search settings")
    frame.search = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    frame.search:SetSize(155, 22)
    frame.search:SetPoint("TOPLEFT", 25, -62)
    frame.search:SetAutoFocus(false)
    frame.search:SetMaxLetters(80)
    frame.search:SetScript("OnTextChanged", function(self) engine:SetOptionSearch(self:GetText()) end)
    frame.search:SetScript("OnEscapePressed", function(self)
        if self:GetText() ~= "" then self:SetText("") else self:ClearFocus() end
    end)
    local navScroll = CreateFrame("ScrollFrame", "AuroEngineOptionsNavigation", frame, "UIPanelScrollFrameTemplate")
    frame.navScroll = navScroll
    navScroll:SetSize(170, 430)
    navScroll:SetPoint("TOPLEFT", 18, -95)
    frame.navList = CreateFrame("Frame", nil, navScroll)
    frame.navList:SetSize(160, 1)
    navScroll:SetScrollChild(frame.navList)
    frame.navigation = { navigationButton(frame.navList, 1) }

    frame.overview = CreateFrame("Frame", nil, frame)
    frame.overview:SetSize(590, 475)
    frame.overview:SetPoint("TOPLEFT", 210, -54)
    frame.page = engine:CreateModuleOptions(frame)
    frame.page:SetPoint("TOPLEFT", 210, -54)
    frame.noResults = label(frame, "GameFontHighlight", 210, -72)
    frame.noResults:SetWidth(550)
    frame.noResults:Hide()
    local overviewTitle = label(frame.overview, "GameFontNormalLarge", 18, -12)
    overviewTitle:SetText("Overview")
    frame.profile = label(frame.overview, "GameFontHighlight", 18, -48)
    frame.pending = label(frame.overview, "GameFontHighlightSmall", 18, -68)
    frame.profiles = label(frame.overview, "GameFontHighlightSmall", 18, -88)
    frame.profiles:SetWidth(400)
    frame.profiles:SetWordWrap(false)

    local input = CreateFrame("EditBox", nil, frame.overview, "InputBoxTemplate")
    input:SetSize(180, 22)
    input:SetPoint("TOPLEFT", 25, -108)
    input:SetAutoFocus(false)
    input:SetMaxLetters(50)
    input:SetScript("OnEscapePressed", input.ClearFocus)
    local status = label(frame.overview, "GameFontHighlightSmall", 18, -138)
    status:SetWidth(400)
    button(frame.overview, "New", 220, function()
        local ok, failure = engine:CreateProfile(input:GetText())
        status:SetText(ok and "Profile created and in use." or failure)
        input:ClearFocus()
        engine:RefreshOptions()
    end)
    button(frame.overview, "Use", 315, function()
        local ok, failure = engine:SetProfile(input:GetText())
        status:SetText(ok and (engine.pendingProfile and "Reload to apply." or "Profile in use.") or failure)
        input:ClearFocus()
        engine:RefreshOptions()
    end)
    button(frame.overview, "Copy", 410, function()
        local ok, failure = engine:CreateProfile(input:GetText(), true)
        status:SetText(ok and "Current settings copied into the new profile, now in use." or failure)
        input:ClearFocus()
        engine:RefreshOptions()
    end)
    button(frame.overview, "Delete", 505, function()
        local ok, failure = engine:RequestDeleteProfile(input:GetText(), function(message) status:SetText(message) end)
        status:SetText(ok and "Confirm deletion in the dialog." or failure)
        input:ClearFocus()
    end)
    local hint = label(frame.overview, "GameFontHighlightSmall", 18, -155)
    hint:SetText("Enter a name. Copy makes a new profile from the current settings. More on the Profiles page.")
    local heading = label(frame.overview, "GameFontNormal", 18, -180)
    heading:SetText("Installed modules")
    local scroll = CreateFrame("ScrollFrame", "AuroEngineOptionsScroll", frame.overview, "UIPanelScrollFrameTemplate")
    scroll:SetSize(380, 240)
    scroll:SetPoint("TOPLEFT", 18, -202)
    frame.list = CreateFrame("Frame", nil, scroll)
    frame.list:SetSize(360, 1)
    scroll:SetScrollChild(frame.list)
    frame.rows = {}
    frame.empty = label(frame.list, "GameFontHighlightSmall", 0, -7)
    local combatNote = label(frame.overview, "GameFontHighlightSmall", 18, -455)
    combatNote:SetText("Protected changes wait until combat ends.")
    frame:SetScript("OnShow", function() engine:RefreshOptions() end)
    frame:Hide()
    UISpecialFrames[#UISpecialFrames + 1] = "AuroEngineOptions"
    return frame
end

function engine:ToggleOptions()
    if not self.ace then
        print("AuroUI: settings are not available. Type /auro db for details.")
        return
    end
    if not window then window = createWindow() end
    if window:IsShown() then window:Hide() else window:Show() end
end

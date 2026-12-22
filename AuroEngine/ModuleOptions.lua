-- A module's settings page: one row per setting, drawn with the AuroUI
-- controls. Rows are pooled by type and reused on every refresh, and they
-- anchor to both edges, so resizing the window reflows them without
-- rebuilding. Advanced settings show only with "Show advanced settings";
-- disabled settings stay visible, muted, with their reason.
--
-- The engine owns a module's on/off state here, the same for every module:
-- the switch beside the page title, and one line under it saying why the
-- page is locked (off, paused by another addon, failed, starting). While a
-- module is off its settings are locked, except those marked whenOff (a
-- Blizzard option the module only offers a shortcut to).
--
-- Headers split a page into sections. A page with two or more shows one
-- section at a time; the sidebar lists them under the page and remembers the
-- open one per module. A search shows every match, advanced ones included.
-- Subheaders group controls inside a section and notes explain one. Toggles,
-- sliders, choices, colors and buttons flow in two columns when the page is
-- wide enough; headers, subheaders, notes and text boxes take the full width.
local _, engine = ...
local UI, Skin = engine.UI, engine.Skin

local ROW_GAP, DESCRIPTION_GAP = 14, 4
local COLUMN_MIN, COLUMN_GAP = 260, 28
local FULL_WIDTH = { header = true, subheader = true, note = true, text = true, custom = true }

function engine:GetSettingChoices(setting)
    local choices = setting.choices
    if type(choices) == "function" then choices = choices() end
    assert(type(choices) == "table", "AuroEngine: select choices must be a list.")
    return choices
end

local function matches(haystack, tokens)
    haystack = haystack:lower()
    for _, token in ipairs(tokens) do
        if not haystack:find(token, 1, true) then return false end
    end
    return true
end

function engine:FindModuleSettings(module, query)
    local options = module.options or {}
    local settings = options.settings or {}
    local tokens = {}
    for token in query:lower():gmatch("%S+") do tokens[#tokens + 1] = token end
    if #tokens == 0 then return settings, true end
    local base = module.name .. " " .. engine:ModuleTitle(module.name) .. " " .. (options.description or "")
    local result, header, headerAdded = {}, nil, false
    for _, setting in ipairs(settings) do
        if setting.type == "header" then
            header, headerAdded = setting, false
        elseif setting.type ~= "subheader" and setting.type ~= "note" then
            local path = base .. " " .. (header and header.label or "") .. " "
                .. setting.label .. " " .. (setting.description or "")
            if matches(path, tokens) then
                if header and not headerAdded then
                    result[#result + 1] = header
                    headerAdded = true
                end
                result[#result + 1] = setting
            end
        end
    end
    return result, #result > 0 or matches(base, tokens)
end

local function value(field)
    if type(field) == "function" then return field() end
    return field
end

local function isDisabled(setting)
    return value(setting.disabled) == true
end

-- Rows -------------------------------------------------------------------------------

local function ready(row)
    return row.module and row.module.status == "ready"
end

-- A module (not an engine page) that is set up but turned off.
function engine:IsModuleOff(module)
    return not module.builtin and module.status == "ready" and not self:IsModuleEnabled(module.name)
end

-- Turns a module on or off from the settings window, and says what happened
-- in the footer: at once, after combat or after a reload.
function engine:ToggleModuleFromOptions(name, on)
    local ok, state = self:SetModuleEnabled(name, on)
    self:SetOptionsStatus(self:ModuleSwitchMessage(name, on, ok, state))
    return ok, state
end

-- What the line under a page title says, and the action it offers, by state.
local function pageState(module)
    local status = module.status
    if module.builtin or status == "ready" and engine:IsModuleEnabled(module.name) then return nil end
    if status == "ready" then
        return engine:ModuleTitle(module.name) .. " is off. Its settings are kept; turn it on to change them.", "on"
    elseif status == "paused" then
        return "Paused because " .. tostring(module.conflict) .. " is loaded, which does the same job.", "allow"
    elseif status == "failed" then
        return "Could not start" .. (module.problem and (": " .. module.problem) or ".")
            .. " Type /auro logs for details; /auro reset " .. (module.options.command or module.name)
            .. " restores its defaults.", nil
    elseif status == "incompatible" then
        return "Not available on this client.", nil
    end
    return "Starting. Its settings appear once it is ready.", nil
end

local function changed()
    engine:RefreshOptions()
end

local function createRow(parent, kind)
    local row = CreateFrame("Frame", nil, parent)
    row.kind = kind
    if kind == "header" then
        row.control = UI.Header(row, "")
        row.control:SetPoint("TOPLEFT")
        row.control:SetPoint("TOPRIGHT")
        row.label = row.control.label
        row.controlHeight = 36
        return row
    elseif kind == "subheader" then
        row.label = UI.Text(row, "", "label", "text")
        row.label:SetPoint("BOTTOMLEFT", 0, 2)
        row.label:SetPoint("RIGHT")
        row.label:SetWordWrap(false)
        row.controlHeight = 22
        return row
    elseif kind == "note" then
        row.label = UI.Text(row, "", "body", "muted")
        row.label:SetPoint("TOPLEFT")
        row.label:SetPoint("RIGHT")
        row.label:SetWordWrap(true)
        row.controlHeight = 0
        return row
    end
    if kind == "toggle" then
        row.control = UI.Toggle(row, "", function() return ready(row) and row.setting.get() end,
            function(on)
                if not ready(row) then return end
                row.setting.set(on)
                changed()
            end)
        row.label = row.control.label
        row.controlHeight = 24
    elseif kind == "range" then
        row.slider = UI.Slider(row, "", 0, 1, 1, function() return ready(row) and row.setting.get() end,
            function(number)
                if not ready(row) then return end
                row.setting.set(number)
                changed()
            end)
        row.control = row.slider.slider
        row.label = row.slider.label
        row.value = row.slider.value
        row.controlHeight = 42
    elseif kind == "select" then
        row.select = UI.Select(row, "", function()
            if not ready(row) then return {} end
            return engine:GetSettingChoices(row.setting)
        end, function() return ready(row) and row.setting.get() end, function(choice)
            if not ready(row) then return end
            row.setting.set(choice)
            changed()
        end)
        row.control = row.select.button
        row.label = row.select.label
        row.controlHeight = 46
    elseif kind == "color" then
        row.label = UI.Text(row, "", "label")
        row.label:SetPoint("LEFT", row, "TOPLEFT", 0, -12)
        row.control = UI.ColorSwatch(row, function() return ready(row) and row.setting.get() or nil end,
            function(color)
                if not ready(row) then return end
                local checked, problem = engine:CheckSettingValue(row.setting, color)
                if checked == nil then print("AuroUI: " .. problem); return end
                row.setting.set(checked)
                changed()
            end, function() return row.setting and row.setting.label end, 60, 22)
        row.control:SetPoint("TOPRIGHT", 0, -1)
        row.label:SetPoint("RIGHT", row.control, "LEFT", -8, 0)
        row.controlHeight = 24
    elseif kind == "text" then
        row.label = UI.Text(row, "", "label")
        row.label:SetPoint("TOPLEFT")
        row.label:SetPoint("RIGHT")
        row.control = UI.EditBox(row, 200, 22)
        row.control:SetPoint("TOPLEFT", 0, -20)
        row.control:SetPoint("RIGHT")
        local function save(edit)
            if not ready(row) or edit.saving then return end
            local text = edit:GetText()
            if text == (row.setting.get() or "") then return end
            local checked, problem = engine:CheckSettingValue(row.setting, text)
            edit.saving = true
            if checked == nil then
                print("AuroUI: " .. problem)
                edit:SetText(row.setting.get() or "")
            else
                row.setting.set(checked)
                changed()
            end
            edit.saving = nil
        end
        row.control:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        row.control:HookScript("OnEditFocusLost", save)
        row.controlHeight = 44
    elseif kind == "button" then
        row.plain = UI.Button(row, "", 240, 24, function()
            if not ready(row) then return end
            row.setting.action()
            changed()
        end)
        row.confirm = UI.ConfirmButton(row, "", 240, 24)
        row.plain:SetPoint("TOPLEFT")
        row.confirm:SetPoint("TOPLEFT")
        row.controlHeight = 24
    elseif kind == "custom" then
        -- The module builds the control; the row keeps one per setting.
        row.label = UI.Text(row, "", "label")
        row.label:SetPoint("TOPLEFT")
        row.label:SetPoint("RIGHT")
        row.customs = {}
        row.controlHeight = 20
    end
    local holder = row.slider or row.select or (kind == "toggle" and row.control)
    if holder then
        holder:SetPoint("TOPLEFT")
        holder:SetPoint("TOPRIGHT")
    end
    row.description = UI.Text(row, "", "body", "muted")
    row.description:SetPoint("TOPLEFT", 0, -(row.controlHeight + DESCRIPTION_GAP))
    row.description:SetPoint("RIGHT")
    row.description:SetWordWrap(true)
    return row
end

local function bindRow(row, module, setting)
    -- Engine pages rebuild their setting tables on each refresh, so a row is
    -- "the same" when it shows the same module's setting of the same label.
    local key = module.name .. "\0" .. tostring(setting.key or setting.label)
    local rebound = row.boundKey ~= key
    row.boundKey = key
    row.module, row.setting = module, setting
    if row.kind == "header" or row.kind == "subheader" then
        row.label:SetText(setting.label)
        return
    elseif row.kind == "note" then
        row.label:SetText(tostring(value(setting.text) or ""))
        return
    end
    -- A module that is off locks its page; the line under the title says why.
    local locked = engine:IsModuleOff(module) and not setting.whenOff
    local enabled = ready(row) and not locked and not isDisabled(setting)
    if row.kind == "toggle" then
        row.label:SetText(setting.label)
        row.control:SetEnabled(enabled)
        row.control:Refresh()
    elseif row.kind == "range" then
        row.label:SetText(setting.label)
        if rebound then row.slider:SetRange(setting.min, setting.max, setting.step, setting.format) end
        row.slider:SetEnabled(enabled)
        row.slider:Refresh()
    elseif row.kind == "select" then
        row.label:SetText(setting.label)
        row.select:SetEnabled(enabled)
    elseif row.kind == "color" then
        row.label:SetText(setting.label)
        row.control:SetEnabled(enabled)
        row.control:Refresh()
        Skin:Text(row.label, enabled and "text" or "muted")
    elseif row.kind == "text" then
        row.label:SetText(setting.label)
        row.control:SetMaxLetters(setting.maxLetters or 200)
        if not row.control:HasFocus() then row.control:SetText(ready(row) and setting.get() or "") end
        row.control:SetEnabled(enabled)
        Skin:Text(row.label, enabled and "text" or "muted")
    elseif row.kind == "button" then
        row.plain:SetShown(not setting.confirm)
        row.confirm:SetShown(setting.confirm == true)
        row.control = setting.confirm and row.confirm or row.plain
        if setting.confirm then
            if rebound then
                row.confirm:SetAction(setting.label, function()
                    if not ready(row) then return end
                    row.setting.action()
                    changed()
                end)
            end
        else
            row.plain:SetText(setting.label)
        end
        row.control:SetEnabled(enabled)
    elseif row.kind == "custom" then
        row.label:SetText(setting.label)
        Skin:Text(row.label, enabled and "text" or "muted")
        if rebound then
            for _, control in pairs(row.customs) do control:Hide() end
            local control = row.customs[key]
            if not control then
                control = setting.build(row)
                control:ClearAllPoints()
                control:SetPoint("TOPLEFT", 0, -20)
                control:SetPoint("RIGHT")
                row.customs[key] = control
            end
            row.control = control
            control:Show()
        end
        row.controlHeight = 20 + (value(setting.height) or 24)
        row.description:SetPoint("TOPLEFT", 0, -(row.controlHeight + DESCRIPTION_GAP))
        if setting.refresh then setting.refresh(row.control, enabled, setting) end
    end
    local description = setting.description or ""
    if isDisabled(setting) and not locked then
        local reason = value(setting.disabledReason)
        description = (reason and reason ~= "" and ("Unavailable: " .. reason) or "Unavailable right now.")
            .. (description ~= "" and ("\n" .. description) or "")
    end
    row.description:SetText(description)
    Skin:Text(row.description, "muted")
end

local function rowHeight(row)
    if row.kind == "header" or row.kind == "subheader" then return row.controlHeight end
    if row.kind == "note" then return math.max(1, math.ceil(row.label:GetStringHeight() or 0)) end
    local text = row.description:GetText() or ""
    if text == "" then return row.controlHeight end
    return row.controlHeight + DESCRIPTION_GAP + math.ceil(row.description:GetStringHeight() or 0)
end

-- Page --------------------------------------------------------------------------------

function engine:CreateModuleOptions(parent)
    local page = CreateFrame("Frame", nil, parent)
    -- The module's own switch, beside the title (not on engine pages).
    page.switch = UI.Toggle(page, "On", function()
        return page.module ~= nil and engine:IsModuleEnabled(page.module.name)
    end, function(on)
        if page.module then
            engine:ToggleModuleFromOptions(page.module.name, on)
            engine:RefreshOptions()
        end
    end)
    page.switch:SetWidth(56)
    page.switch:SetPoint("TOPRIGHT", 0, 2)
    UI.Tooltip(page.switch, "Turn this module on or off",
        "Its settings are kept either way. Some modules finish turning off after a reload.")
    -- The module's quick actions (options.controls), beside the switch while
    -- it is on: Bindings, Sort, Report and the like.
    page.controls = {}
    local previous = page.switch
    for slot = 1, 2 do
        local control = UI.Button(page, "", 96, 22, function()
            local module = page.module
            local option = module and module.status == "ready" and module.options.controls
                and module.options.controls[slot]
            if option then
                option.action()
                engine:RefreshOptions()
            end
        end)
        control:SetPoint("TOPRIGHT", previous, "TOPLEFT", -8, previous == page.switch and 1 or 0)
        local function option()
            local module = page.module
            return module and module.options.controls and module.options.controls[slot]
        end
        UI.Tooltip(control, function() return control:GetText() end, function()
            local current = option()
            local text = current and current.description
            if type(text) == "function" then text = text() end
            return text
        end)
        -- An action that opens one of Blizzard's windows (Opener.lua).
        control:HookScript("OnEnter", function()
            local current = option()
            local target = current and current.opens and current.opens()
            if not target then return end
            engine.Opener:Arm(control, { LeftButton = target }, function()
                engine.Skin:Flat(control, "control", "border")
                control:HideHint()
            end, current.opened, function()
                engine.Skin:Flat(control, "hover", "accent")
                control:ShowHint()
            end)
        end)
        control:Hide()
        page.controls[slot] = control
        previous = control
    end
    page.title = UI.Text(page, "", "title", "accent")
    page.title:SetPoint("TOPLEFT", 0, 0)
    page.title:SetPoint("RIGHT", page.switch, "LEFT", -8, 0)
    page.title:SetWordWrap(false)
    -- The module's slash command, beside its name.
    page.command = UI.Text(page, "", "label", "muted")
    page.command:SetWordWrap(false)
    page.info = UI.Text(page, "", "body", "muted")
    page.info:SetPoint("TOPLEFT", page.title, "BOTTOMLEFT", 0, -6)
    page.info:SetPoint("RIGHT")
    page.info:SetWordWrap(true)
    -- Why the page is locked, and the one action that unlocks it.
    page.state = UI.Text(page, "", "body", "accent")
    page.state:SetPoint("TOPLEFT", page.info, "BOTTOMLEFT", 0, -6)
    page.state:SetPoint("RIGHT")
    page.state:SetWordWrap(true)
    page.action = UI.Button(page, "", 120, 22, function()
        local module = page.module
        if not module then return end
        if page.actionKind == "on" then
            engine:ToggleModuleFromOptions(module.name, true)
        elseif page.actionKind == "allow" then
            local conflict = module.conflict -- AllowModule clears it
            local ok, failure = engine:AllowModule(module.name)
            engine:SetOptionsStatus(ok and (engine:ModuleTitle(module.name) .. " runs alongside " .. tostring(conflict) .. ".")
                or failure)
        end
        engine:RefreshOptions()
    end)
    page.action:SetPoint("TOPLEFT", page.state, "BOTTOMLEFT", 0, -6)
    page.scroll = UI.ScrollArea(page)
    page.scroll:SetPoint("BOTTOMRIGHT")
    page.list = page.scroll.content
    page.rows, page.pool, page.sections, page.sectionOf = {}, {}, {}, {}
    page.scroll:HookScript("OnSizeChanged", function() engine:LayoutModuleOptions(page) end)
    page:Hide()
    return page
end

-- Places the visible rows: full-width rows on their own line, the others in
-- pairs when two columns of at least COLUMN_MIN fit. Called after binding
-- and on resize.
function engine:LayoutModuleOptions(page)
    local width = page.scroll:Width() - 4
    local columns = width >= COLUMN_MIN * 2 + COLUMN_GAP
    local half = columns and math.floor((width - COLUMN_GAP) / 2) or width
    page.columns = columns
    local offset, open, openHeight = 0, false, 0
    for index, row in ipairs(page.rows) do
        local full = FULL_WIDTH[row.kind] or not columns
        row:SetWidth(full and width or half)
        local height = rowHeight(row)
        row:SetHeight(height)
        row:ClearAllPoints()
        if not full and open then
            -- The right-hand cell of a pair.
            row:SetPoint("TOPLEFT", half + COLUMN_GAP, -offset)
            row.column = 2
            offset = offset + math.max(openHeight, height)
            open = false
        else
            if open then offset, open = offset + openHeight, false end
            if index > 1 then offset = offset + (row.kind == "header" and ROW_GAP + 4 or ROW_GAP) end
            row:SetPoint("TOPLEFT", 0, -offset)
            row.column = 1
            if full then offset = offset + height else open, openHeight = true, height end
        end
    end
    if open then offset = offset + openHeight end
    page.list:SetHeight(math.max(1, offset + 8))
    page.scroll:Update()
end

-- Shows one of the page's sections (the sidebar's entries under the page).
function engine:ShowModuleSection(page, index)
    if not (page.module and page.sections[index]) then return false end
    page.section = index
    -- By label: sections come and go as advanced or hidden settings change.
    page.sectionOf[page.module.name] = page.sections[index].label
    return true
end

-- Splits settings into the intro (before the first header) and sections.
-- Hidden settings are left out unless searching; advanced ones too unless
-- shown or searching, and each section counts the advanced ones it hides.
-- Subheaders and sections left with nothing under them are dropped.
local function splitSections(all, showAdvanced, searching)
    local intro = { items = {}, hidden = 0 }
    local sections, current = {}, intro
    for _, setting in ipairs(all) do
        if searching or value(setting.hidden) ~= true then
            if setting.type == "header" then
                current = { label = setting.label, header = setting, items = {}, hidden = 0 }
                sections[#sections + 1] = current
            elseif setting.advanced and not showAdvanced and not searching then
                current.hidden = current.hidden + 1
            else
                current.items[#current.items + 1] = setting
            end
        end
    end
    local function prune(group)
        local items = group.items
        for i = #items, 1, -1 do
            local nextItem = items[i + 1]
            if items[i].type == "subheader" and (nextItem == nil or nextItem.type == "subheader") then
                table.remove(items, i)
            end
        end
        for _, item in ipairs(items) do
            if item.type ~= "subheader" and item.type ~= "note" then return true end
        end
        return group.hidden > 0
    end
    prune(intro) -- the intro may be a note alone
    for i = #sections, 1, -1 do
        if not prune(sections[i]) then table.remove(sections, i) end
    end
    return intro, sections
end

local function hiddenNote(count)
    return { type = "note", label = "advanced:" .. count,
        text = count .. (count == 1 and " advanced setting is" or " advanced settings are")
            .. " hidden here. Turn on Show advanced settings below, or search for it by name." }
end

-- The settings a page draws, in order: the intro, then one section or all of them.
local function pageSettings(intro, sections, only)
    local list = {}
    local function add(group)
        if group.header then list[#list + 1] = group.header end
        for _, item in ipairs(group.items) do list[#list + 1] = item end
        if group.hidden > 0 then list[#list + 1] = hiddenNote(group.hidden) end
    end
    add(intro)
    if only then add(only) else for _, section in ipairs(sections) do add(section) end end
    return list
end

local function placeHeader(page)
    local message, action = pageState(page.module)
    page.state:SetText(message or "")
    page.state:SetShown(message ~= nil)
    page.actionKind = action
    if action == "on" then
        page.action:SetText("Turn on")
    elseif action == "allow" then
        page.action:SetText("Use anyway")
    end
    page.action:SetShown(action ~= nil)
    local below = action and page.action or (message and page.state or page.info)
    page.scroll:ClearAllPoints()
    page.scroll:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -12)
    page.scroll:SetPoint("BOTTOMRIGHT")
end

function engine:RefreshModuleOptions(page, module, filteredSettings)
    page.module = module
    page.title:SetText(engine:ModuleTitle(module.name))
    local options = module.options
    page.command:SetText(options.command and ("/auro " .. options.command) or "")
    page.command:ClearAllPoints()
    page.command:SetPoint("BOTTOMLEFT", page.title, "BOTTOMLEFT",
        math.ceil(page.title:GetStringWidth() or 0) + 10, 1)
    page.command:SetPoint("RIGHT", page.switch, "LEFT", -8, 0)
    local switchable = not module.builtin and module.status == "ready"
    page.switch:SetShown(switchable)
    if switchable then page.switch:Refresh() end
    -- Quick actions show only while the module is on; the title and command
    -- stop short of the leftmost one.
    local controls = switchable and engine:IsModuleEnabled(module.name) and options.controls or {}
    local edge = page.switch
    for slot, control in ipairs(page.controls) do
        local option = controls[slot]
        if option then
            control:SetText(option.label())
            control:SetWidth(math.max(72, math.ceil(control.label:GetStringWidth() or 0) + 24))
            control:Show()
            edge = control
        else
            control:Hide()
        end
    end
    page.title:SetPoint("RIGHT", edge, "LEFT", -8, 0)
    page.command:SetPoint("RIGHT", edge, "LEFT", -8, 0)
    page.info:SetText(options.about or options.description or (module.builtin and "" or "Module settings."))
    placeHeader(page)
    local all = module.status == "ready" and (filteredSettings or options.settings) or {}
    -- A search shows every match, hidden and advanced ones included.
    local searching = filteredSettings ~= nil and filteredSettings ~= options.settings
    local intro, sections = splitSections(all or {}, self:ShowsAdvancedSettings(), searching)
    -- Two or more sections: one at a time, the last one opened on this page.
    local paged = not searching and #sections > 1
    page.section = nil
    if paged then
        page.section = 1
        for index, section in ipairs(sections) do
            if section.label == page.sectionOf[module.name] then page.section = index; break end
        end
    end
    page.sections = paged and sections or {}
    local settings = pageSettings(intro, sections, paged and sections[page.section] or nil)
    if #settings == 0 and module.status == "ready" then
        page.info:SetText("No settings are available yet.")
    end
    -- page.rows lists this refresh's rows in order; page.pool keeps every row
    -- ever made, by type, for reuse.
    local used, rows = {}, {}
    for i, setting in ipairs(settings) do
        local kind = setting.type
        local pool = page.pool[kind] or {}
        page.pool[kind] = pool
        used[kind] = (used[kind] or 0) + 1
        local row = pool[used[kind]]
        if not row then
            row = createRow(page.list, kind)
            pool[used[kind]] = row
        end
        bindRow(row, module, setting)
        row:Show()
        rows[i] = row
    end
    for kind, pool in pairs(page.pool) do
        for i = (used[kind] or 0) + 1, #pool do pool[i]:Hide() end
    end
    page.rows = rows
    self:LayoutModuleOptions(page)
    -- Wrapped text can report its height a frame late in the client.
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if page:IsShown() and page.rows == rows then engine:LayoutModuleOptions(page) end
        end)
    end
end

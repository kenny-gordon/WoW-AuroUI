-- A module's settings page: one row per setting, drawn with the AuroUI
-- controls. Rows are pooled by type and reused on every refresh, and they
-- anchor to both edges, so resizing the window reflows them without
-- rebuilding. Advanced settings show only with "Show advanced settings";
-- disabled settings stay visible, muted, with their reason.
local _, engine = ...
local UI, Skin = engine.UI, engine.Skin

local ROW_GAP, DESCRIPTION_GAP = 14, 4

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
    local base = module.name .. " " .. (options.description or "")
    local result, header, headerAdded = {}, nil, false
    for _, setting in ipairs(settings) do
        if setting.type == "header" then
            header, headerAdded = setting, false
        else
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
    if row.kind == "header" then
        row.label:SetText(setting.label)
        return
    end
    local enabled = ready(row) and not isDisabled(setting)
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
    end
    local description = setting.description or ""
    if isDisabled(setting) then
        local reason = value(setting.disabledReason)
        description = (reason and reason ~= "" and ("Unavailable: " .. reason) or "Unavailable right now.")
            .. (description ~= "" and ("\n" .. description) or "")
    end
    row.description:SetText(description)
    Skin:Text(row.description, "muted")
end

local function rowHeight(row)
    if row.kind == "header" then return row.controlHeight end
    local text = row.description:GetText() or ""
    if text == "" then return row.controlHeight end
    return row.controlHeight + DESCRIPTION_GAP + math.ceil(row.description:GetStringHeight() or 0)
end

-- Page --------------------------------------------------------------------------------

function engine:CreateModuleOptions(parent)
    local page = CreateFrame("Frame", nil, parent)
    page.title = UI.Text(page, "", "title", "accent")
    page.title:SetPoint("TOPLEFT", 0, 0)
    page.title:SetPoint("RIGHT")
    page.info = UI.Text(page, "", "body", "muted")
    page.info:SetPoint("TOPLEFT", page.title, "BOTTOMLEFT", 0, -6)
    page.info:SetPoint("RIGHT")
    page.info:SetWordWrap(true)
    page.scroll = UI.ScrollArea(page)
    page.scroll:SetPoint("TOPLEFT", page.info, "BOTTOMLEFT", 0, -12)
    page.scroll:SetPoint("BOTTOMRIGHT")
    page.list = page.scroll.content
    page.rows, page.pool = {}, {}
    page.scroll:HookScript("OnSizeChanged", function() engine:LayoutModuleOptions(page) end)
    page:Hide()
    return page
end

-- Places the visible rows top to bottom. Called after binding and on resize.
function engine:LayoutModuleOptions(page)
    local width = page.scroll:Width() - 4
    local offset, first = 0, true
    for _, row in ipairs(page.rows) do
        do
            if not first then offset = offset + (row.kind == "header" and ROW_GAP + 4 or ROW_GAP) end
            first = false
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -offset)
            row:SetWidth(width)
            local height = rowHeight(row)
            row:SetHeight(height)
            offset = offset + height
        end
    end
    page.list:SetHeight(math.max(1, offset + 8))
    page.scroll:Update()
end

function engine:RefreshModuleOptions(page, module, filteredSettings)
    page.title:SetText(module.name)
    local description = module.options.description
    local message = module.status == "ready" and (description or "Module settings.")
        or ("Module is " .. module.status .. (module.conflict and (" because " .. module.conflict .. " is loaded.") or "."))
    page.info:SetText(message)
    local all = module.status == "ready" and (filteredSettings or module.options.settings) or {}
    local advanced = self:ShowsAdvancedSettings()
    -- A search shows every match; otherwise hidden settings stay off the page.
    local searching = filteredSettings ~= nil and filteredSettings ~= module.options.settings
    -- Advanced settings, and headers left with nothing under them, stay hidden.
    local settings = {}
    for _, setting in ipairs(all or {}) do
        if (advanced or not setting.advanced) and (searching or value(setting.hidden) ~= true) then
            settings[#settings + 1] = setting
        end
    end
    for i = #settings, 1, -1 do
        if settings[i].type == "header" and (i == #settings or settings[i + 1].type == "header") then
            table.remove(settings, i)
        end
    end
    if #settings == 0 and module.status == "ready" then
        page.info:SetText(#(all or {}) > 0 and "Only advanced settings here; turn on Show advanced settings below."
            or "No settings are available yet.")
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
end

local _, engine = ...
local nextSlider = 0
local CONFIRM_SECONDS = 3

function engine:GetSettingChoices(setting)
    local choices = setting.choices
    if type(choices) == "function" then choices = choices() end
    assert(type(choices) == "table", "AuroEngine: select choices must be a list.")
    return choices
end

local function formatValue(setting, value)
    if setting.format then return setting.format(value) end
    if value % 1 == 0 then return tostring(value) end
    return (string.format("%.2f", value):gsub("0+$", ""))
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

local function text(parent, template, x, y, width)
    local label = parent:CreateFontString(nil, "ARTWORK", template)
    label:SetPoint("TOPLEFT", x, y)
    label:SetWidth(width)
    label:SetJustifyH("LEFT")
    return label
end

local function rowHeight(kind)
    if kind == "header" then return 36 end
    if kind == "range" then return 84 end
    return 66
end

local function createRow(parent, kind)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(535, rowHeight(kind))
    row.kind = kind
    if kind == "header" then
        row.label = text(row, "GameFontNormal", 0, -6, 520)
    elseif kind == "toggle" then
        row.control = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.control:SetSize(26, 26)
        row.control:SetPoint("TOPLEFT", 0, -2)
        row.label = text(row, "GameFontHighlight", 32, -6, 495)
        row.description = text(row, "GameFontHighlightSmall", 32, -28, 495)
        row.control:SetScript("OnClick", function(self)
            if not row.module or row.module.status ~= "ready" then return end
            row.setting.set(not not self:GetChecked())
            engine:RefreshOptions()
        end)
    elseif kind == "button" then
        row.control = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.control:SetSize(230, 24)
        row.control:SetPoint("TOPLEFT", 0, -2)
        row.description = text(row, "GameFontHighlightSmall", 0, -32, 520)
        row.control:SetScript("OnClick", function(self)
            if not row.module or row.module.status ~= "ready" then return end
            local setting = row.setting
            if setting.confirm and not (row.armedUntil and GetTime() <= row.armedUntil) then
                row.armedUntil = GetTime() + CONFIRM_SECONDS
                self:SetText("Click again to confirm")
                local armedKey = row.boundKey
                if C_Timer and C_Timer.After then
                    C_Timer.After(CONFIRM_SECONDS, function()
                        if row.boundKey == armedKey and row.armedUntil and GetTime() >= row.armedUntil then
                            row.armedUntil = nil
                            self:SetText(row.setting.label)
                        end
                    end)
                end
                return
            end
            row.armedUntil = nil
            setting.action()
            engine:RefreshOptions()
        end)
    elseif kind == "select" then
        row.label = text(row, "GameFontHighlight", 0, -6, 260)
        row.control = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.control:SetSize(220, 24)
        row.control:SetPoint("TOPLEFT", 270, -2)
        row.control:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.description = text(row, "GameFontHighlightSmall", 0, -32, 520)
        row.control:SetScript("OnClick", function(_, mouseButton)
            if not row.module or row.module.status ~= "ready" then return end
            local setting = row.setting
            local choices = engine:GetSettingChoices(setting)
            if #choices == 0 then return end
            local current = setting.get()
            local index = 0
            for i, choice in ipairs(choices) do
                if choice.value == current then index = i; break end
            end
            if mouseButton == "RightButton" then
                index = index <= 1 and #choices or index - 1
            else
                index = index >= #choices and 1 or index + 1
            end
            setting.set(choices[index].value)
            engine:RefreshOptions()
        end)
    else
        row.label = text(row, "GameFontHighlight", 0, -4, 420)
        row.value = text(row, "GameFontHighlightSmall", 450, -4, 80)
        row.description = text(row, "GameFontHighlightSmall", 0, -63, 520)
        nextSlider = nextSlider + 1
        row.control = CreateFrame("Slider", "AuroEngineOptionSlider" .. nextSlider, row, "OptionsSliderTemplate")
        row.control:SetSize(400, 16)
        row.control:SetPoint("TOPLEFT", 5, -31)
        row.control:SetScript("OnValueChanged", function(_, value)
            if row.syncing or not row.module or row.module.status ~= "ready" then return end
            local setting = row.setting
            value = math.max(setting.min, math.min(setting.max, value))
            value = setting.min + math.floor((value - setting.min) / setting.step + 0.5) * setting.step
            value = math.max(setting.min, math.min(setting.max, value))
            value = tonumber(string.format("%.4f", value))
            if value == setting.get() then return end
            setting.set(value)
            engine:RefreshOptions()
        end)
    end
    return row
end

function engine:CreateModuleOptions(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetSize(590, 475)
    page.title = text(page, "GameFontNormalLarge", 0, -6, 550)
    page.info = text(page, "GameFontHighlightSmall", 0, -35, 550)
    local combatNote = text(page, "GameFontHighlightSmall", 0, -455, 550)
    combatNote:SetText("Protected changes wait until combat ends.")
    local scroll = CreateFrame("ScrollFrame", "AuroEngineModuleOptionsScroll", page, "UIPanelScrollFrameTemplate")
    page.scroll = scroll
    scroll:SetSize(550, 385)
    scroll:SetPoint("TOPLEFT", 0, -62)
    page.list = CreateFrame("Frame", nil, scroll)
    page.list:SetSize(535, 1)
    scroll:SetScrollChild(page.list)
    page.rows = {}
    page:Hide()
    return page
end

function engine:RefreshModuleOptions(page, module, filteredSettings)
    page.title:SetText(module.name)
    local description = module.options.description
    local message = module.status == "ready" and (description or "Module settings.")
        or ("Module is " .. module.status .. (module.conflict and (" because " .. module.conflict .. " is loaded.") or "."))
    page.info:SetText(message)
    local settings = module.status == "ready" and (filteredSettings or module.options.settings) or {}
    settings = settings or {}
    if #settings == 0 and module.status == "ready" then page.info:SetText("No settings are available yet.") end
    local offset = 0
    for i, setting in ipairs(settings) do
        local row = page.rows[i]
        if not row or row.kind ~= setting.type then
            if row then row:Hide() end
            row = createRow(page.list, setting.type)
            page.rows[i] = row
        end
        row.module, row.setting = module, setting
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -offset)
        if row.label then row.label:SetText(setting.label) end
        if row.description then row.description:SetText(setting.description or "") end
        if setting.type == "toggle" then
            row.control:SetChecked(setting.get())
        elseif setting.type == "button" then
            local key = module.name .. " " .. setting.label
            if row.boundKey ~= key then row.armedUntil = nil end
            row.boundKey = key
            local armed = row.armedUntil and GetTime() <= row.armedUntil
            row.control:SetText(armed and "Click again to confirm" or setting.label)
        elseif setting.type == "select" then
            local current, shown = setting.get(), nil
            for _, choice in ipairs(engine:GetSettingChoices(setting)) do
                if choice.value == current then shown = choice.label; break end
            end
            row.control:SetText(shown or "No choices available")
        elseif setting.type == "range" then
            local value = setting.get()
            row.value:SetText(formatValue(setting, value))
            row.syncing = true
            row.control:SetMinMaxValues(setting.min, setting.max)
            row.control:SetValueStep(setting.step)
            if row.control.SetObeyStepOnDrag then row.control:SetObeyStepOnDrag(true) end
            row.control:SetValue(value)
            row.syncing = false
        end
        row:Show()
        offset = offset + rowHeight(setting.type)
    end
    for i = #settings + 1, #page.rows do page.rows[i]:Hide() end
    page.list:SetHeight(math.max(1, offset))
end

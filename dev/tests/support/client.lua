-- Shared mock of the WoW widget API for the suite tests.
--
--   local client = dofile("dev/tests/support/client.lua")
--   client.install(env)            -- CreateFrame, UIParent, GameTooltip, ...
--   local frame = client.widget("Frame")
--   client.methods                 -- the method table, for a test's own
--                                  -- widgets to fall back on
--
-- Widgets keep what tests look at as plain fields: text, hidden, width,
-- height, points, value, checked, enabled, textColor, colorTexture,
-- vertexColor, font, scale, events, scripts. Scripts fire as in the client:
-- OnShow/OnHide on a real change, OnEnable/OnDisable, OnValueChanged,
-- OnTextChanged for edit boxes, and HookScript chains after SetScript.
-- Any method not listed is accepted and does nothing.
local unpack = table.unpack or unpack
local client = {}
local methods = {}
client.methods = methods

-- Compiles a secure snippet or other source text to run with env as its
-- globals, on Lua 5.1 (the game's) and 5.4 alike.
function client.compile(source, name, env)
    if setfenv then
        local chunk, failure = loadstring(source, name)
        if chunk then setfenv(chunk, env) end
        return chunk, failure
    end
    return load(source, name, "t", env)
end
-- Combat lockdown (support/lockdown.lua): in combat, protected frames refuse
-- insecure changes. client.lockdown:AsBlizzard(fn) runs fn as secure code.
local lockdown = dofile("dev/tests/support/lockdown.lua").new(function()
    local check = client.env and client.env.InCombatLockdown
    return type(check) == "function" and check() or false
end)
client.lockdown = lockdown

local function noop() end
local isSecureTemplate = dofile("dev/tests/support/lockdown.lua").isSecureTemplate
local meta = {
    __index = function(_, key)
        local method = methods[key]
        if method then return method end
        if type(key) == "string" and key:match("^%u") then return noop end
    end,
}

function client.widget(kind, name, parent)
    local frame = setmetatable({ kind = kind or "Frame", name = name, parent = parent, scripts = {}, events = {},
        hidden = false, enabled = true, width = 100, height = 20, scale = 1, points = {} }, meta)
    lockdown:Adopt(frame, parent)
    return frame
end

-- Gives a test's own widget the shared methods for anything it lacks.
function client.extend(object)
    object.scripts = object.scripts or {}
    object.events = object.events or {}
    return setmetatable(object, meta)
end

local function fire(self, script, ...)
    local handler = self.scripts[script]
    if handler then return handler(self, ...) end
end
client.fire = fire

-- Scripts and events.
function methods:SetScript(script, fn) self.scripts[script] = fn end
function methods:GetScript(script) return self.scripts[script] end
function methods:HookScript(script, fn)
    local previous = self.scripts[script]
    self.scripts[script] = previous and function(...) previous(...); fn(...) end or fn
end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:RegisterUnitEvent(event, unit) self.events[event] = unit or true end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:UnregisterAllEvents() self.events = {} end
function methods:IsEventRegistered(event)
    local unit = self.events[event]
    if unit == nil then return false end
    return true, unit ~= true and unit or nil
end
function methods:GetObjectType() return self.kind end
function methods:GetName() return self.name end
function methods:GetParent() return self.parent end
function methods:SetParent(parent) self.parent = parent end
function methods:IsForbidden() return false end
-- A test helper: click as the player would.
function methods:Click(mouseButton)
    if self.enabled == false then return end
    return fire(self, "OnClick", mouseButton or "LeftButton")
end

-- Visibility.
function methods:Show()
    if not self.hidden then return end
    self.hidden = false
    fire(self, "OnShow")
end
function methods:Hide()
    if self.hidden then return end
    self.hidden = true
    fire(self, "OnHide")
end
function methods:SetShown(shown) if shown then self:Show() else self:Hide() end end
function methods:IsShown() return not self.hidden end
function methods:IsVisible()
    local region = self
    while region do
        if region.hidden then return false end
        region = region.parent
    end
    return true
end

-- Geometry.
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:SetWidth(width) self.width = width end
function methods:SetHeight(height) self.height = height end
function methods:GetWidth() return self.width or 100 end
function methods:GetHeight() return self.height or 20 end
function methods:GetSize() return self.width, self.height end
-- As in the client, setting an anchor point that is already set replaces it.
function methods:SetPoint(...)
    self.points = self.points or {}
    local point = ...
    for i, existing in ipairs(self.points) do
        if existing[1] == point then table.remove(self.points, i); break end
    end
    self.points[#self.points + 1] = { ... }
    self.point = { ... }
end
function methods:ClearAllPoints() self.points = {}; self.point = nil end
function methods:GetNumPoints() return #(self.points or {}) end
function methods:GetPoint(i) return unpack((self.points or {})[i or 1] or self.point or {}) end
function methods:SetAllPoints(target) self.allPoints = target or true end
function methods:GetCenter() return self.centerX or 500, self.centerY or 300 end
function methods:GetLeft() return self.left or 100 end
function methods:GetTop() return self.top or 700 end
function methods:SetScale(scale) self.scale = scale end
function methods:GetScale() return self.scale or 1 end
function methods:GetEffectiveScale() return self.scale or 1 end
function methods:SetFrameLevel(level) self.level = level end
function methods:GetFrameLevel() return self.level or 1 end
function methods:IsMouseOver() return self.mouseOver or false end
function methods:StartMoving() self.moving = true end
function methods:StartSizing() self.sizing = true end
function methods:StopMovingOrSizing() self.moving, self.sizing = false, false end

-- State.
function methods:SetEnabled(enabled)
    enabled = enabled and true or false
    if (self.enabled ~= false) == enabled then return end
    self.enabled = enabled
    fire(self, enabled and "OnEnable" or "OnDisable")
end
function methods:Enable() self:SetEnabled(true) end
function methods:Disable() self:SetEnabled(false) end
function methods:IsEnabled() return self.enabled ~= false end
function methods:SetChecked(checked) self.checked = checked end
function methods:GetChecked() return self.checked end
function methods:SetMinMaxValues(minimum, maximum) self.minimum, self.maximum = minimum, maximum end
function methods:GetMinMaxValues() return self.minimum, self.maximum end
function methods:SetValueStep(step) self.step = step end
function methods:SetValue(value)
    if self.minimum then value = math.max(self.minimum, math.min(self.maximum, value)) end
    self.value = value
    fire(self, "OnValueChanged", value)
end
function methods:GetValue() return self.value end
function methods:SetVerticalScroll(value) self.scroll = value end
function methods:GetVerticalScroll() return self.scroll or 0 end
function methods:SetScrollChild(child) self.scrollChild = child end
function methods:SetAttribute(key, value) self.attributes = self.attributes or {}; self.attributes[key] = value end
function methods:GetAttribute(key) return self.attributes and self.attributes[key] end

-- Text.
-- The client refuses text on a font string with no font yet ("Font not set"):
-- every font string needs SetFont or SetFontObject before its first text.
function methods:SetText(text)
    if self.kind == "FontString" and not self.font and not self.fontObject and text ~= nil and text ~= "" then
        error("FontString:SetText(): Font not set", 2)
    end
    self.text = text
    if self.kind == "EditBox" then fire(self, "OnTextChanged", true) end
end
function methods:GetText() return self.text or (self.kind == "EditBox" and "" or nil) end
function methods:SetFont(path, size, flags)
    if self.rejectFont and path == self.rejectFont then return false end
    self.font = { path, size, flags }
    return true
end
function methods:GetFont() if self.font then return unpack(self.font) end end
function methods:SetFontObject(object) self.fontObject = object end
function methods:GetFontObject() return self.fontObject end
function methods:SetTextColor(...) self.textColor = { ... } end
function methods:GetStringHeight()
    if not self.text or self.text == "" then return 0 end
    local lines = 1
    for _ in tostring(self.text):gmatch("\n") do lines = lines + 1 end
    return lines * 14
end
function methods:GetStringWidth() return #(self.text or "") * 6 end
function methods:SetFocus() self.focused = true; fire(self, "OnEditFocusGained") end
function methods:ClearFocus()
    if not self.focused then return end
    self.focused = false
    fire(self, "OnEditFocusLost")
end
function methods:HasFocus() return self.focused or false end

-- Textures.
function methods:SetColorTexture(...) self.colorTexture = { ... } end
function methods:SetVertexColor(...) self.vertexColor = { ... } end
function methods:SetTexture(texture) self.texture = texture end
function methods:GetTexture() return self.texture end
function methods:SetAtlas(atlas) self.atlas = atlas end
function methods:GetAtlas() return self.atlas end
function methods:SetTexCoord(...) self.texCoord = { ... } end
function methods:SetShadowColor(...) self.shadowColor = { ... } end
function methods:SetShadowOffset(x, y) self.shadowOffset = { x, y } end
function methods:GetShadowOffset() return unpack(self.shadowOffset or { 0, 0 }) end

-- Status bars and cooldowns.
function methods:SetStatusBarTexture(texture) self.barTexture = texture end
function methods:GetStatusBarTexture() return nil end
function methods:SetStatusBarColor(...) self.barColor = { ... } end
function methods:GetStatusBarColor() if self.barColor then return unpack(self.barColor) end end
function methods:SetSwipeColor(...) self.swipeColor = { ... } end
function methods:GetSwipeColor() if self.swipeColor then return unpack(self.swipeColor) end end

-- Children.
function methods:CreateTexture() return client.widget("Texture", nil, self) end
function methods:CreateFontString() return client.widget("FontString", nil, self) end
-- Line textures: thickness, rotation and the two ends as fields.
function methods:CreateLine() return client.widget("Line", nil, self) end
function methods:SetThickness(thickness) self.thickness = thickness end
function methods:SetStartPoint(point, relative, x, y) self.startPoint = { point, relative, x, y } end
function methods:SetEndPoint(point, relative, x, y) self.endPoint = { point, relative, x, y } end
function methods:SetRotation(radians) self.rotation = radians end
function methods:GetRotation() return self.rotation or 0 end

-- Blizzard's secure group header, simplified: while visible, any attribute
-- change (and showing it) runs its update, which makes child buttons from
-- startingIndex as the client does, gives each its unit (firing
-- OnAttributeChanged), shows the used ones and hides the rest. The party is
-- env.groupRoster (units other than the player). In a raid (env.groupInRaid)
-- a showRaid header lists env.raidRoster, raid1 first, five to a group,
-- filtered by groupFilter. header.updates counts runs. As in the client, a
-- used button is anchored by the header's point (and a new column by
-- columnAnchorPoint) without clearing its older anchors; only spare buttons
-- are cleared.
local OPPOSITE = { TOP = "BOTTOM", BOTTOM = "TOP", LEFT = "RIGHT", RIGHT = "LEFT" }
function client.groupHeader(header, env)
    header.updates = 0
    local setAttribute = methods.SetAttribute
    local function update(self)
        if not self:IsVisible() then return end
        self.updates = self.updates + 1
        local a = self.attributes or {}
        local roster, units = env.groupRoster or {}, {}
        if self.template == "SecureGroupPetHeaderTemplate" then
            -- Pets: env.groupPets in a party, env.raidPets in a raid.
            local pets = env.groupInRaid and (a.showRaid and env.raidPets) or (not env.groupInRaid and a.showParty
                and env.groupPets) or {}
            for _, unit in ipairs(pets) do units[#units + 1] = unit end
        elseif env.groupInRaid and a.groupFilter and a.groupFilter:find("MAINTANK", 1, true) then
            -- The main tank list: env.mainTanks.
            if a.showRaid then
                for _, unit in ipairs(env.mainTanks or {}) do units[#units + 1] = unit end
            end
        elseif env.groupInRaid then
            if a.showRaid then
                local wanted = {}
                for group in tostring(a.groupFilter or "1,2,3,4,5,6,7,8"):gmatch("%d") do wanted[tonumber(group)] = true end
                for i, unit in ipairs(env.raidRoster or {}) do
                    if wanted[math.ceil(i / 5)] then units[#units + 1] = unit end
                end
            end
        elseif #roster == 0 then
            if a.showSolo then units[1] = "player" end
        elseif a.showParty or a.showSolo then
            if a.showPlayer then units[1] = "player" end
            for _, unit in ipairs(roster) do units[#units + 1] = unit end
        end
        if a.sortMethod == "NAME" then table.sort(units) end
        local start = a.startingIndex or 1
        local perColumn = a.unitsPerColumn or #units
        local finish = math.min(start - 1 + perColumn * (a.maxColumns or 1), #units)
        local n = 0
        local point, columnPoint = a.point or "TOP", a.columnAnchorPoint
        local multiColumn = #units > perColumn and (a.maxColumns or 1) > 1
        for i = start, finish do
            n = n + 1
            local button = a["child" .. n]
            if not button then
                button = env.CreateFrame(a.templateType or "Button", (self.name or "Header") .. "UnitButton" .. n,
                    self, a.template)
                setAttribute(self, "child" .. n, button)
            end
            if n == 1 then
                button:SetPoint(point, self, point, 0, 0)
                if multiColumn then button:SetPoint(columnPoint, self, columnPoint, 0, 0) end
            elseif multiColumn and (n - 1) % perColumn == 0 then
                button:SetPoint(columnPoint, a["child" .. (n - perColumn)], OPPOSITE[columnPoint], 0, 0)
            else
                button:SetPoint(point, a["child" .. (n - 1)], OPPOSITE[point], a.xOffset or 0, a.yOffset or 0)
            end
            setAttribute(button, "unit", units[i])
            if button.scripts.OnAttributeChanged then button.scripts.OnAttributeChanged(button, "unit", units[i]) end
            button:Show()
        end
        local extra = n + 1
        while a["child" .. extra] do
            local button = a["child" .. extra]
            setAttribute(button, "unit", nil)
            if button.scripts.OnAttributeChanged then button.scripts.OnAttributeChanged(button, "unit", nil) end
            button:Hide()
            button:ClearAllPoints()
            extra = extra + 1
        end
    end
    local secureUpdate = update
    update = function(self) return lockdown:AsBlizzard(secureUpdate, self) end
    header.Update = update
    -- The client runs the update when the header becomes visible, also by
    -- its parent showing.
    if header.parent and header.parent.HookScript then
        header.parent:HookScript("OnShow", function() update(header) end)
    end
    function header:SetAttribute(key, value)
        lockdown:Guard(self, "SetAttribute")
        setAttribute(self, key, value)
        update(self)
    end
    function header:Show()
        lockdown:Guard(self, "Show")
        if not self.hidden then return end
        self.hidden = false
        update(self)
    end
    return header
end

-- Installs CreateFrame and the common globals into a test environment.
-- options.onCreate(frame, kind, name, parent, template) sees every new frame.
function client.install(env, options)
    options = options or {}
    local created = {}
    client.env = env
    env.CreateFrame = function(kind, name, parent, template)
        lockdown:GuardCreate(template)
        local frame = client.widget(kind, name, parent)
        frame.template = template
        if isSecureTemplate(template) then lockdown:Protect(frame, template) end
        if template == "SecureGroupHeaderTemplate" or template == "SecureGroupPetHeaderTemplate" then
            client.groupHeader(frame, env)
        end
        created[#created + 1] = frame
        if name then env[name] = frame end
        if options.onCreate then options.onCreate(frame, kind, name, parent, template) end
        return frame
    end
    env.UIParent = env.UIParent or client.widget("Frame", "UIParent")
    if not getmetatable(env.UIParent) then setmetatable(env.UIParent, meta) end
    env.UIParent.width, env.UIParent.height = env.UIParent.width or 1920, env.UIParent.height or 1080
    env.GameTooltip = env.GameTooltip or client.widget("GameTooltip", "GameTooltip")
    env.UISpecialFrames = env.UISpecialFrames or {}
    env.GetPhysicalScreenSize = env.GetPhysicalScreenSize or function() return 1920, 1080 end
    env.STANDARD_TEXT_FONT = env.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    env.ReloadUI = env.ReloadUI or function() env.reloaded = true end
    -- State drivers: "visibility" shows the frame, or hides it while
    -- env.groupInRaid is set and the driver hides in a raid.
    -- Only "[group:raid] a; b" (or no condition) is understood; call
    -- env.RefreshStateDrivers() after changing env.groupInRaid.
    local driven = {}
    local function evaluate(frame)
        local value = frame.drivers and frame.drivers.visibility
        if not value then return end
        local inRaid, otherwise = value:match("^%[group:raid%] (%a+); (%a+)$")
        local result = inRaid and (env.groupInRaid and inRaid or otherwise) or value
        lockdown:AsBlizzard(function()
            if result == "hide" then frame:Hide() else frame:Show() end
        end)
    end
    env.RegisterStateDriver = env.RegisterStateDriver or function(frame, key, value)
        lockdown:Guard(frame, "RegisterStateDriver")
        frame.drivers = frame.drivers or {}
        frame.drivers[key] = value
        driven[frame] = true
        evaluate(frame)
    end
    env.UnregisterStateDriver = env.UnregisterStateDriver or function(frame, key)
        if frame.drivers then frame.drivers[key] = nil end
    end
    env.RefreshStateDrivers = function()
        for frame in pairs(driven) do evaluate(frame) end
    end
    return created
end

-- Every guarded method refuses insecure changes to protected frames in combat.
lockdown:Wrap(methods)

-- Finds created widgets by a field test, for locating controls by text.
function client.find(list, test)
    for _, object in ipairs(list) do
        if test(object) then return object end
    end
end

-- Opens a section of the settings page shown in the window by its header
-- label; a page with one section (or a search) shows everything already.
function client.openSection(engine, page, label)
    if #page.sections == 0 then return end
    for index, section in ipairs(page.sections) do
        if section.label == label then
            assert(engine:ShowOptionsSection(index), label)
            return
        end
    end
    error("no section " .. tostring(label), 2)
end

-- The row showing a setting, opening the section that holds it first.
function client.row(engine, page, label)
    for index, section in ipairs(page.sections) do
        for _, item in ipairs(section.items) do
            if item.label == label then
                if page.section ~= index then assert(engine:ShowOptionsSection(index)) end
            end
        end
    end
    local row = client.find(page.rows, function(row) return row.setting and row.setting.label == label end)
    return assert(row, label)
end

return client

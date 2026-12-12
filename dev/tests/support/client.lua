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

local function noop() end
local meta = {
    __index = function(_, key)
        local method = methods[key]
        if method then return method end
        if type(key) == "string" and key:match("^%u") then return noop end
    end,
}

function client.widget(kind, name, parent)
    return setmetatable({ kind = kind or "Frame", name = name, parent = parent, scripts = {}, events = {},
        hidden = false, enabled = true, width = 100, height = 20, scale = 1, points = {} }, meta)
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
function methods:SetText(text)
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

-- Installs CreateFrame and the common globals into a test environment.
-- options.onCreate(frame, kind, name, parent, template) sees every new frame.
function client.install(env, options)
    options = options or {}
    local created = {}
    env.CreateFrame = function(kind, name, parent, template)
        local frame = client.widget(kind, name, parent)
        frame.template = template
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
    return created
end

-- Finds created widgets by a field test, for locating controls by text.
function client.find(list, test)
    for _, object in ipairs(list) do
        if test(object) then return object end
    end
end

return client

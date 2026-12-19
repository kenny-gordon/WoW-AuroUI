-- Declarative settings. A module setting may name a `key` (a dotted path into
-- the module's profile settings) instead of writing get/set itself; the engine
-- then reads, validates, saves and applies it:
--   { type = "range", key = "units.player.width", label = "Width", min = 150, max = 400, step = 1,
--     apply = function(value, db) ... end, safe = true }
-- apply(value, db) runs after the value is saved; safe = true defers it until
-- combat ends; reload = true saves the value and asks for /reload instead.
-- Types: header, toggle, range, select, color ({ r, g, b }, each 0-1), text
-- (a string; optional maxLetters and validate(text) -> ok, reason) and button.
-- For the page's organisation: subheader (groups controls inside a section)
-- and note (a paragraph: text is a string or a function returning one; its
-- label only names it). For a control the types don't cover: custom, with
-- build(row) -> frame (made once per setting and placed under the label),
-- height (pixels, or a function returning them; default 24) and an optional
-- refresh(control, enabled, setting) run on every refresh. The control saves
-- its own values. Docs/Reviews/Menus-Review-2026-12.md has the rules
-- for naming and ordering sections.
-- advanced, disabled, disabledReason and hidden (a boolean or function; hidden
-- settings are left off the page except while searching) are accepted for the
-- settings window.
-- engine:SetOption(module, key, value) behaves exactly like the window.
local _, engine = ...

local KEY_PATTERN = "^[%w_]+$"

local function splitKey(key)
    if key:find("^%.") or key:find("%.$") or key:find("%.%.") then return end
    local parts = {}
    for part in key:gmatch("[^%.]+") do
        if not part:match(KEY_PATTERN) then return end
        parts[#parts + 1] = part
    end
    if #parts > 0 then return parts end
end

local function optional(value, kind)
    return value == nil or type(value) == kind
end

function engine:ValidateSettings(settings)
    for _, setting in ipairs(settings) do
        assert(type(setting) == "table" and type(setting.label) == "string" and setting.label ~= "",
            "AuroEngine: settings require a label.")
        assert(optional(setting.description, "string"), "AuroEngine: setting descriptions must be text.")
        assert(optional(setting.advanced, "boolean"), "AuroEngine: setting advanced must be a boolean.")
        assert(optional(setting.whenOff, "boolean"), "AuroEngine: setting whenOff must be a boolean.")
        assert(setting.disabled == nil or type(setting.disabled) == "boolean" or type(setting.disabled) == "function",
            "AuroEngine: setting disabled must be a boolean or function.")
        assert(setting.disabledReason == nil or type(setting.disabledReason) == "string"
            or type(setting.disabledReason) == "function", "AuroEngine: disabledReason must be text or a function.")
        assert(setting.hidden == nil or type(setting.hidden) == "boolean" or type(setting.hidden) == "function",
            "AuroEngine: setting hidden must be a boolean or function.")
        local kind = setting.type
        if kind == "toggle" or kind == "range" or kind == "select" or kind == "color" or kind == "text" then
            if setting.key ~= nil and not setting.keyBound then
                assert(type(setting.key) == "string" and splitKey(setting.key),
                    "AuroEngine: setting keys are dotted names such as units.player.width.")
                assert(setting.get == nil and setting.set == nil,
                    "AuroEngine: a setting uses either key or get and set, not both.")
                assert(optional(setting.apply, "function") and optional(setting.safe, "boolean")
                    and optional(setting.reload, "boolean"),
                    "AuroEngine: setting apply must be a function; safe and reload booleans.")
            else
                assert(type(setting.get) == "function" and type(setting.set) == "function",
                    "AuroEngine: settings require a key, or get and set functions.")
            end
            if kind == "range" then
                assert(optional(setting.format, "function"), "AuroEngine: range format must be a function.")
                assert(type(setting.min) == "number" and type(setting.max) == "number"
                    and type(setting.step) == "number" and setting.min < setting.max and setting.step > 0,
                    "AuroEngine: invalid setting range.")
            elseif kind == "select" then
                assert(type(setting.choices) == "table" or type(setting.choices) == "function",
                    "AuroEngine: select settings require choices.")
            elseif kind == "text" then
                assert(setting.maxLetters == nil or (type(setting.maxLetters) == "number" and setting.maxLetters >= 1
                    and setting.maxLetters <= 1000), "AuroEngine: text maxLetters must be 1-1000.")
                assert(optional(setting.validate, "function"), "AuroEngine: text validate must be a function.")
            end
        elseif kind == "button" then
            assert(type(setting.action) == "function", "AuroEngine: setting buttons require an action.")
            assert(optional(setting.confirm, "boolean"), "AuroEngine: button confirm must be a boolean.")
        elseif kind == "note" then
            assert(type(setting.text) == "string" or type(setting.text) == "function",
                "AuroEngine: notes require text.")
        elseif kind == "custom" then
            assert(type(setting.build) == "function", "AuroEngine: custom settings require a build function.")
            assert(optional(setting.refresh, "function"), "AuroEngine: custom refresh must be a function.")
            assert(setting.height == nil or type(setting.height) == "function"
                or (type(setting.height) == "number" and setting.height > 0),
                "AuroEngine: custom height must be a positive number or a function.")
        else
            assert(kind == "header" or kind == "subheader", "AuroEngine: unknown setting type.")
        end
    end
end

local function findSetting(module, key)
    for _, setting in ipairs(module.options.settings or {}) do
        if setting.key == key then return setting end
    end
end

local function locate(root, key)
    local parts = splitKey(key)
    if not parts then return end
    local parent = root
    for i = 1, #parts - 1 do
        parent = parent[parts[i]]
        if type(parent) ~= "table" then return end
    end
    return parent, parts[#parts]
end

-- Gives keyed settings get and set functions bound to the module.
function engine:BindSettings(module)
    for _, setting in ipairs(module.options.settings or {}) do
        if setting.key and not setting.keyBound then
            local key = setting.key
            setting.get = function() return engine:GetOption(module.name, key) end
            setting.set = function(value)
                local ok, failure = engine:SetOption(module.name, key, value)
                if not ok then print("AuroUI: " .. failure) end
            end
            setting.keyBound = true
        end
    end
end

function engine:GetOption(name, key)
    local module = self.modules[name]
    if not module or not module.store then return nil end
    local parent, last = locate(module.store.profile, key)
    if parent then return parent[last] end
end

local function checkValue(setting, value)
    if setting.type == "toggle" then
        if type(value) ~= "boolean" then return nil, setting.label .. " must be on or off." end
        return value
    elseif setting.type == "range" then
        if type(value) ~= "number" or value ~= value then return nil, setting.label .. " must be a number." end
        if value < setting.min or value > setting.max then
            return nil, setting.label .. " must be between " .. setting.min .. " and " .. setting.max .. "."
        end
        local steps = math.floor((value - setting.min) / setting.step + 0.5)
        value = setting.min + steps * setting.step
        value = tonumber(string.format("%.4f", value))
        return math.min(value, setting.max)
    elseif setting.type == "color" then
        if not engine.Appearance.IsColor(value) then
            return nil, setting.label .. " must be a color: three numbers from 0 to 1."
        end
        return { value[1], value[2], value[3] }
    elseif setting.type == "text" then
        if type(value) ~= "string" then return nil, setting.label .. " must be text." end
        value = value:gsub("[%c|]", ""):match("^%s*(.-)%s*$")
        if #value > (setting.maxLetters or 200) then
            return nil, setting.label .. " is longer than " .. (setting.maxLetters or 200) .. " letters."
        end
        if setting.validate then
            local ok, reason = setting.validate(value)
            if not ok then return nil, reason or (setting.label .. " was not accepted.") end
        end
        return value
    end
    for _, choice in ipairs(engine:GetSettingChoices(setting)) do
        if choice.value == value then return value end
    end
    return nil, tostring(value) .. " is not a choice for " .. setting.label .. "."
end

-- Saves and applies a keyed setting. Returns true (and "reload" when the change
-- waits for /reload), or nil and a message.
function engine:SetOption(name, key, value)
    local module = self.modules[name]
    if not module or module.status ~= "ready" or not module.store then
        return nil, tostring(name) .. " is not running."
    end
    local setting = findSetting(module, key)
    if not setting then return nil, name .. " has no setting " .. tostring(key) .. "." end
    -- A module that is off keeps its settings; only whenOff ones change.
    if not module.builtin and not setting.whenOff and not self:IsModuleEnabled(name) then
        return nil, "Turn on " .. name .. " first."
    end
    if setting.disabled == true or (type(setting.disabled) == "function" and setting.disabled()) then
        return nil, setting.label .. " is not available right now."
    end
    local checked, failure = checkValue(setting, value)
    if checked == nil then return nil, failure end
    local db = module.store.profile
    local parent, last = locate(db, key)
    if not parent then return nil, name .. " cannot store " .. key .. "." end
    local current = parent[last]
    if current == checked then return true end
    if type(checked) == "table" and type(current) == "table" and current[1] == checked[1]
        and current[2] == checked[2] and current[3] == checked[3] then
        return true
    end
    parent[last] = checked
    self:Fire("OptionChanged", name, key, checked)
    if setting.reload then
        module.reloadNeeded = true
        print("AuroUI: " .. setting.label .. " applies after /reload.")
        return true, "reload"
    end
    if setting.apply then
        local work = function() self:Protect(name, "setting:" .. key, setting.apply, checked, db) end
        if setting.safe then module:WhenSafe("setting:" .. key, work) else work() end
    end
    return true
end

-- Returns every keyed setting under a header to its default.
function engine:ResetSettingsSection(name, header)
    local module = self.modules[name]
    if not module or module.status ~= "ready" then return nil, tostring(name) .. " is not running." end
    local inSection, count = false, 0
    for _, setting in ipairs(module.options.settings or {}) do
        if setting.type == "header" then
            inSection = setting.label == header
        elseif inSection and setting.key then
            local parent, last = locate(module.options.defaults or {}, setting.key)
            if parent and parent[last] ~= nil then
                local ok = self:SetOption(name, setting.key, parent[last])
                if ok then count = count + 1 end
            end
        end
    end
    return count
end

-- Whether a module's keyed setting would take value, without saving it.
-- Returns the checked value, or nil and a message.
function engine:CheckOptionValue(name, key, value)
    local module = self.modules[name]
    if not module then return nil, tostring(name) .. " is not installed." end
    local setting = findSetting(module, key)
    if not setting then return nil, name .. " has no setting " .. tostring(key) .. "." end
    return checkValue(setting, value)
end

-- The window checks get/set settings the same way keyed ones are checked.
function engine:CheckSettingValue(setting, value)
    return checkValue(setting, value)
end

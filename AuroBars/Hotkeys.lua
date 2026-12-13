local addonName, bars = ...
local engine = AuroEngine
local isSecret = AuroEngine.IsSecret
local entries, nextId = {}, 0
local prefixes = {
    "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton",
    "MultiBarLeftButton", "MultiBarRightButton", "MultiBar5Button",
    "MultiBar6Button", "MultiBar7Button",
}
local rules = {}
local keyNames = {}
local function addKey(global, english, short)
    local localized = _G[global]
    if type(localized) == "string" and localized ~= "" and not keyNames[localized] then
        keyNames[localized] = short
    end
    if not keyNames[english] then keyNames[english] = short end
end
for _, spec in ipairs({
    { "KEY_BUTTON3", "Middle Mouse", "M3" },
    { "KEY_MOUSEWHEELUP", "Mouse Wheel Up", "WU" },
    { "KEY_MOUSEWHEELDOWN", "Mouse Wheel Down", "WD" },
    { "KEY_NUMPADPLUS", "Num Pad Plus", "N+" },
    { "KEY_NUMPADMINUS", "Num Pad Minus", "N-" },
    { "KEY_NUMPADMULTIPLY", "Num Pad Multiply", "N*" },
    { "KEY_NUMPADDIVIDE", "Num Pad Divide", "N/" },
    { "KEY_NUMPADDECIMAL", "Num Pad Decimal", "N." },
    { "KEY_NUMLOCK", "Num Lock", "NL" },
    { "KEY_PAGEUP", "Page Up", "PU" },
    { "KEY_PAGEDOWN", "Page Down", "PD" },
    { "KEY_SPACE", "Spacebar", "Spc" },
    { "KEY_INSERT", "Insert", "Ins" },
    { "KEY_DELETE", "Delete", "Del" },
    { "KEY_HOME", "Home", "Hm" },
    { "KEY_END", "End", "End" },
    { "KEY_BACKSPACE", "Backspace", "BS" },
    { "KEY_CAPSLOCK", "Capslock", "Cap" },
    { "KEY_ESCAPE", "Escape", "Esc" },
    { "KEY_ENTER", "Enter", "Ent" },
    { "KEY_UP", "Up Arrow", "Up" },
    { "KEY_DOWN", "Down Arrow", "Dn" },
    { "KEY_LEFT", "Left Arrow", "Lt" },
    { "KEY_RIGHT", "Right Arrow", "Rt" },
}) do
    addKey(spec[1], spec[2], spec[3])
end
for i = 4, 31 do addKey("KEY_BUTTON" .. i, "Mouse Button " .. i, "M" .. i) end
for i = 0, 9 do addKey("KEY_NUMPAD" .. i, "Num Pad " .. i, "N" .. i) end
for _, spec in ipairs({
    { "SHIFT_KEY_TEXT", "SHIFT", "S", "s" },
    { "CTRL_KEY_TEXT", "CTRL", "C", "c" },
    { "ALT_KEY_TEXT", "ALT", "A", "a" },
    { "META_KEY_TEXT", "META", "M", "m" },
}) do
    local localized = _G[spec[1]]
    if type(localized) == "string" and localized ~= "" then
        rules[#rules + 1] = { localized .. "-", spec[3] }
    end
    rules[#rules + 1] = { spec[2] .. "-", spec[3] }
    rules[#rules + 1] = { spec[4] .. "-", spec[3] }
end

local function shorten(text)
    local result = ""
    while true do
        local found
        for _, rule in ipairs(rules) do
            if text:sub(1, #rule[1]) == rule[1] then
                result, text, found = result .. rule[2], text:sub(#rule[1] + 1), true
                break
            end
        end
        if not found then return result .. (keyNames[text] or text) end
    end
end

-- Short hotkeys: AuroBars on with the setting on.
local function shortening()
    return bars.active and bars.db ~= nil and bars.db.shortHotkeys == true
end

local function usable(text)
    return not isSecret(text) and type(text) == "string"
end

local function render(entry)
    local current = entry.label:GetText()
    if not usable(current) or not usable(entry.original) then
        entry.rendered = nil
        return
    end
    local display
    if shortening() then
        display = shorten(entry.original)
    elseif entry.rendered and current == entry.rendered then
        display = entry.original
    else
        entry.rendered = nil
        return
    end
    if display ~= current then
        entry.applying = true
        local ok, failure = pcall(entry.label.SetText, entry.label, display)
        entry.applying = false
        if not ok then error("AuroBars: hotkey update failed: " .. tostring(failure), 0) end
    end
    entry.rendered = shortening() and display or nil
end

local function onText(entry)
    if entry.applying then return end
    local text = entry.label:GetText()
    if not usable(text) then
        entry.original, entry.rendered = nil, nil
        return
    end
    entry.original = text
    if shortening() then
        engine:WhenSafe(addonName .. ":hotkey:" .. entry.id, function() render(entry) end)
    end
end

local function scan()
    for _, prefix in ipairs(prefixes) do
        for i = 1, 12 do
            local name = prefix .. i
            local button = _G[name]
            local label = button and (button.HotKey or _G[name .. "HotKey"])
            if label and not entries[label] then
                nextId = nextId + 1
                local entry = { label = label, id = nextId, original = label:GetText() }
                entries[label] = entry
                hooksecurefunc(label, "SetText", function()
                    local ok, failure = xpcall(function() onText(entry) end, function(err) return err end)
                    if not ok then geterrorhandler()("AuroBars: hotkey hook failed: " .. tostring(failure)) end
                end)
            end
        end
    end
end

function bars:ApplyHotkeys()
    if shortening() then scan() end
    for _, entry in pairs(entries) do render(entry) end
end

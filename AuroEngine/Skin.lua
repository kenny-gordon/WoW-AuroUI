-- Shared flat appearance. Changing the palette, accent or opacity repaints
-- registered surfaces in place; it never changes frame geometry.
-- Palette values are carried over from EverSuit's EverCore (same author).
local _, engine = ...
local Skin = {}
engine.Skin = Skin

local palettes = {
    charcoal = {
        window  = { 0.05, 0.05, 0.05, 0.96 },
        surface = { 0.05, 0.05, 0.05, 1 },
        panel   = { 0.08, 0.08, 0.08, 1 },
        control = { 0.12, 0.12, 0.12, 1 },
        hover   = { 0.17, 0.17, 0.17, 1 },
        line    = { 0.18, 0.18, 0.18, 1 },
    },
    graphite = {
        window  = { 0.11, 0.11, 0.115, 0.96 },
        surface = { 0.11, 0.11, 0.115, 1 },
        panel   = { 0.145, 0.145, 0.15, 1 },
        control = { 0.195, 0.195, 0.205, 1 },
        hover   = { 0.25, 0.25, 0.265, 1 },
        line    = { 0.28, 0.28, 0.295, 1 },
    },
    obsidian = {
        window  = { 0.012, 0.012, 0.014, 0.96 },
        surface = { 0.012, 0.012, 0.014, 1 },
        panel   = { 0.035, 0.035, 0.04, 1 },
        control = { 0.075, 0.075, 0.085, 1 },
        hover   = { 0.125, 0.125, 0.14, 1 },
        line    = { 0.13, 0.13, 0.145, 1 },
    },
    slate = {
        window  = { 0.065, 0.08, 0.10, 0.96 },
        surface = { 0.065, 0.08, 0.10, 1 },
        panel   = { 0.09, 0.11, 0.14, 1 },
        control = { 0.14, 0.17, 0.20, 1 },
        hover   = { 0.20, 0.23, 0.27, 1 },
        line    = { 0.24, 0.27, 0.31, 1 },
    },
    steel = {
        window  = { 0.055, 0.06, 0.075, 0.96 },
        surface = { 0.055, 0.06, 0.075, 1 },
        panel   = { 0.075, 0.085, 0.105, 1 },
        control = { 0.115, 0.13, 0.165, 1 },
        hover   = { 0.16, 0.18, 0.22, 1 },
        line    = { 0.18, 0.20, 0.24, 1 },
    },
    midnight = {
        window  = { 0.02, 0.025, 0.04, 0.96 },
        surface = { 0.025, 0.03, 0.05, 1 },
        panel   = { 0.04, 0.05, 0.075, 1 },
        control = { 0.08, 0.09, 0.12, 1 },
        hover   = { 0.14, 0.15, 0.19, 1 },
        line    = { 0.17, 0.19, 0.23, 1 },
    },
    forest = {
        window  = { 0.045, 0.075, 0.055, 0.96 },
        surface = { 0.045, 0.075, 0.055, 1 },
        panel   = { 0.065, 0.105, 0.075, 1 },
        control = { 0.105, 0.155, 0.115, 1 },
        hover   = { 0.155, 0.215, 0.165, 1 },
        line    = { 0.185, 0.245, 0.195, 1 },
    },
    crimson = {
        window  = { 0.085, 0.04, 0.045, 0.96 },
        surface = { 0.085, 0.04, 0.045, 1 },
        panel   = { 0.12, 0.06, 0.065, 1 },
        control = { 0.175, 0.09, 0.095, 1 },
        hover   = { 0.245, 0.13, 0.135, 1 },
        line    = { 0.275, 0.15, 0.155, 1 },
    },
    mocha = {
        window  = { 0.08, 0.06, 0.045, 0.96 },
        surface = { 0.08, 0.06, 0.045, 1 },
        panel   = { 0.11, 0.085, 0.065, 1 },
        control = { 0.16, 0.125, 0.095, 1 },
        hover   = { 0.22, 0.175, 0.135, 1 },
        line    = { 0.25, 0.2, 0.155, 1 },
    },
    plum = {
        window  = { 0.07, 0.045, 0.09, 0.96 },
        surface = { 0.07, 0.045, 0.09, 1 },
        panel   = { 0.1, 0.065, 0.125, 1 },
        control = { 0.15, 0.1, 0.18, 1 },
        hover   = { 0.21, 0.15, 0.245, 1 },
        line    = { 0.24, 0.17, 0.28, 1 },
    },
}
local paletteChoices = {
    { value = "charcoal", label = "Charcoal" }, { value = "graphite", label = "Graphite" },
    { value = "obsidian", label = "Obsidian" }, { value = "slate", label = "Slate" },
    { value = "steel", label = "Steel" }, { value = "midnight", label = "Midnight" },
    { value = "forest", label = "Forest" }, { value = "crimson", label = "Crimson" },
    { value = "mocha", label = "Mocha" }, { value = "plum", label = "Plum" },
}
local accents = {
    gold   = { 1, 0.75, 0.25, 1 },
    orange = { 1, 0.55, 0.2, 1 },
    red    = { 0.95, 0.32, 0.3, 1 },
    rose   = { 1, 0.45, 0.65, 1 },
    violet = { 0.75, 0.6, 1, 1 },
    blue   = { 0.35, 0.6, 1, 1 },
    cyan   = { 0.2, 0.8, 1, 1 },
    teal   = { 0.25, 0.85, 0.65, 1 },
    green  = { 0.45, 0.85, 0.35, 1 },
    silver = { 0.8, 0.83, 0.88, 1 },
}
local accentChoices = {
    { value = "gold", label = "Gold" }, { value = "orange", label = "Orange" },
    { value = "red", label = "Red" }, { value = "rose", label = "Rose" },
    { value = "violet", label = "Violet" }, { value = "blue", label = "Blue" },
    { value = "cyan", label = "Cyan" }, { value = "teal", label = "Teal" },
    { value = "green", label = "Green" }, { value = "silver", label = "Silver" },
    { value = "class", label = "Class color" },
}

Skin.defaults = { palette = "charcoal", accent = "gold", opacity = 1 }
Skin.MIN_OPACITY = 0.35

-- Live role colors. Consumers keep references to these tables; Apply rewrites
-- their contents rather than replacing them.
local colors = {
    border = { 0, 0, 0, 1 },
    text = { 1, 1, 1, 1 },
    muted = { 0.6, 0.6, 0.6, 1 },
    accent = { 1, 0.75, 0.25, 1 },
}
for role, color in pairs(palettes.charcoal) do colors[role] = { color[1], color[2], color[3], color[4] } end
-- Settings and editor windows stay fully opaque whatever the surface opacity.
colors.opaque = { 0.05, 0.05, 0.05, 1 }
Skin.colors = colors

local surfaces = setmetatable({}, { __mode = "k" })
local texts = setmetatable({}, { __mode = "k" })
local listeners = {}
local warned

local WHITE = "Interface\\Buttons\\WHITE8X8"
local BACKDROP = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }

local function classAccent()
    local _, token = UnitClass("player")
    local color = type(token) == "string" and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    if type(color) == "table" and type(color.r) == "number" then
        return { color.r, color.g, color.b, 1 }
    end
    return accents.gold
end

local function settings()
    return engine.settings and engine.settings.appearance
end

local function valid(key, value)
    if key == "palette" then return palettes[value] ~= nil end
    if key == "accent" then return accents[value] ~= nil or value == "class" end
    if key == "opacity" then
        return type(value) == "number" and value >= Skin.MIN_OPACITY and value <= 1
    end
    return false
end

function Skin:GetChoices(key)
    local source = key == "palette" and paletteChoices or key == "accent" and accentChoices
    assert(source, "AuroEngine: unknown appearance choice list.")
    local result = {}
    for i, choice in ipairs(source) do result[i] = { value = choice.value, label = choice.label } end
    return result
end

function Skin:Get(key)
    local saved = settings()
    local value = saved and saved[key]
    if valid(key, value) then return value end
    return self.defaults[key]
end

function Skin:Set(key, value)
    if not settings() then return nil, "Settings are not initialized." end
    if not valid(key, value) then return nil, "Invalid appearance value for " .. tostring(key) .. "." end
    settings()[key] = value
    self:Apply()
    return true
end

local function paint(frame, info)
    local fill, edge = colors[info.fill], colors[info.border]
    frame:SetBackdropColor(fill[1], fill[2], fill[3], fill[4])
    frame:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4])
end

-- Gives a BackdropTemplate frame a flat fill and an exact 1px border.
-- `fill` and `border` are role names from Skin.colors.
function Skin:Flat(frame, fill, border)
    fill, border = fill or "surface", border or "border"
    assert(colors[fill] and colors[border], "AuroEngine: unknown skin role.")
    assert(type(frame.SetBackdrop) == "function", "AuroEngine: Skin:Flat needs a BackdropTemplate frame.")
    local info = surfaces[frame]
    if info then
        info.fill, info.border = fill, border
    else
        frame:SetBackdrop(BACKDROP)
        info = { fill = fill, border = border }
        surfaces[frame] = info
    end
    paint(frame, info)
    return frame
end

-- Keeps a font string in a skin role color.
function Skin:Text(fontString, role)
    role = role or "text"
    assert(colors[role], "AuroEngine: unknown skin role.")
    texts[fontString] = role
    local color = colors[role]
    fontString:SetTextColor(color[1], color[2], color[3], color[4])
    return fontString
end

-- Registers a function called after every repaint, for surfaces a module
-- paints itself. Returns a function that removes the listener.
function Skin:OnChange(listener)
    assert(type(listener) == "function", "AuroEngine: skin listeners must be functions.")
    listeners[#listeners + 1] = listener
    return function()
        for i, existing in ipairs(listeners) do
            if existing == listener then table.remove(listeners, i); return end
        end
    end
end

function Skin:Apply()
    local saved = settings()
    if saved and not warned then
        for _, key in ipairs({ "palette", "accent", "opacity" }) do
            if saved[key] ~= nil and not valid(key, saved[key]) then
                warned = true
                print("AuroUI: the saved appearance is invalid; defaults are shown until you choose again.")
                break
            end
        end
    end
    local palette = palettes[self:Get("palette")]
    local opacity = self:Get("opacity")
    for role, color in pairs(palette) do
        local target = colors[role]
        target[1], target[2], target[3], target[4] = color[1], color[2], color[3], color[4] * opacity
    end
    local window = palette.window
    colors.opaque[1], colors.opaque[2], colors.opaque[3] = window[1], window[2], window[3]
    local accentName = self:Get("accent")
    local accent = accentName == "class" and classAccent() or accents[accentName]
    local target = colors.accent
    target[1], target[2], target[3], target[4] = accent[1], accent[2], accent[3], 1
    for frame, info in pairs(surfaces) do paint(frame, info) end
    for fontString, role in pairs(texts) do
        local color = colors[role]
        fontString:SetTextColor(color[1], color[2], color[3], color[4])
    end
    local failures = {}
    for _, listener in ipairs(listeners) do
        local ok, failure = xpcall(listener, function(err) return err end)
        if not ok then failures[#failures + 1] = "AuroEngine: skin listener failed: " .. tostring(failure) end
    end
    for _, failure in ipairs(failures) do engine:ReportError("AuroEngine", "skin.listener", failure) end
    engine:Fire("SkinChanged")
end

function engine:BuildAppearanceSettings()
    local function select(key, label, description)
        return {
            type = "select", label = label, description = description,
            choices = function()
                local choices = Skin:GetChoices(key)
                for _, choice in ipairs(choices) do
                    if choice.value == Skin.defaults[key] then choice.label = choice.label .. " (default)" end
                end
                return choices
            end,
            get = function() return Skin:Get(key) end,
            set = function(value) assert(Skin:Set(key, value)) end,
        }
    end
    return {
        { type = "header", label = "Colors and surfaces" },
        select("palette", "Palette",
            "The color family of AuroUI's windows, panels and frames. Every palette keeps white text readable."),
        select("accent", "Accent",
            "Highlights such as selected items and mover outlines. Class color follows this character."),
        { type = "range", label = "Surface opacity", min = Skin.MIN_OPACITY, max = 1, step = 0.05,
          description = "How opaque AuroUI backgrounds are. Text and gameplay colors are unchanged.",
          format = function(value) return math.floor(value * 100 + 0.5) .. "%" end,
          get = function() return Skin:Get("opacity") end,
          set = function(value) assert(Skin:Set("opacity", value)) end },
        { type = "button", label = "Reset appearance", confirm = true,
          description = "Return palette, accent and opacity to their defaults.",
          action = function()
              local saved = settings()
              if not saved then return end
              for key, value in pairs(Skin.defaults) do saved[key] = value end
              Skin:Apply()
          end },
    }
end

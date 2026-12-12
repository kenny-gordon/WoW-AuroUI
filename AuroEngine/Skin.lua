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
local textures = setmetatable({}, { __mode = "k" })
local shadows = setmetatable({}, { __mode = "k" })
local listeners = {}
local warned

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

-- Textures are drawn without pixel snapping so a 1px edge stays exactly one
-- physical pixel wherever the frame sits.
local function unsnapped(texture)
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
    if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
    return texture
end

local function paintTexture(texture, info)
    local color = colors[info.role]
    local alpha = info.alpha or color[4]
    if info.vertex then
        texture:SetVertexColor(color[1], color[2], color[3], alpha)
    else
        texture:SetColorTexture(color[1], color[2], color[3], alpha)
    end
end

local function bind(texture, role, alpha, vertex)
    assert(colors[role], "AuroEngine: unknown skin role " .. tostring(role) .. ".")
    if texture.IsForbidden and texture:IsForbidden() then
        textures[texture] = nil
        return texture
    end
    local info = textures[texture] or {}
    info.role, info.alpha, info.vertex = role, alpha, vertex
    textures[texture] = info
    paintTexture(texture, info)
    return texture
end

-- Fills a texture with a role color, kept in step with the palette.
function Skin:Texture(texture, role, alpha)
    return bind(texture, role, alpha, false)
end

-- Tints a white texture file (an icon) with a role color.
function Skin:Vertex(texture, role, alpha)
    return bind(texture, role, alpha, true)
end

local function sizeEdges(frame, edges)
    local size = engine.Pixel:Px(1, frame)
    edges[1]:SetHeight(size); edges[2]:SetHeight(size)
    edges[3]:SetWidth(size); edges[4]:SetWidth(size)
end

-- Gives any frame a flat fill and an exact 1px border. `fill` and `border`
-- are role names from Skin.colors; calling it again changes the roles (for
-- hover and pressed states) without creating anything new.
function Skin:Flat(frame, fill, border)
    fill, border = fill or "surface", border or "border"
    assert(colors[fill] and colors[border], "AuroEngine: unknown skin role.")
    local info = surfaces[frame]
    if not info then
        info = { background = unsnapped(frame:CreateTexture(nil, "BACKGROUND", nil, -8)), edges = {} }
        info.background:SetAllPoints(frame)
        -- A status bar fills on ARTWORK; its border must draw above the fill.
        local layer = frame.GetObjectType and frame:GetObjectType() == "StatusBar" and "OVERLAY" or "BORDER"
        for i = 1, 4 do info.edges[i] = unsnapped(frame:CreateTexture(nil, layer, nil, 7)) end
        local e = info.edges
        e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT")
        e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT")
        e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT")
        e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT")
        surfaces[frame] = info
    end
    info.fill, info.border = fill, border
    sizeEdges(frame, info.edges)
    self:Texture(info.background, fill)
    for _, edge in ipairs(info.edges) do self:Texture(edge, border) end
    return frame
end

-- The fill and border roles Skin:Flat last gave a frame (nil if none).
function Skin:GetRoles(frame)
    local info = surfaces[frame]
    if info then return info.fill, info.border end
end

-- A soft drop shadow for floating surfaces (windows, menus): three fading
-- rings outside the frame's edges.
local SHADOW_STEPS = { 0.24, 0.12, 0.05 }

local function layoutShadow(frame, rings)
    local step, drop = engine.Pixel:Px(2, frame), engine.Pixel:Px(1, frame)
    for i, ring in ipairs(rings) do
        local outer, inner = step * i, step * (i - 1)
        local top, bottom, left, right = ring[1], ring[2], ring[3], ring[4]
        for _, side in ipairs(ring) do side:ClearAllPoints() end
        top:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", -outer, inner - drop)
        top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", outer, outer - drop)
        bottom:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -outer, -inner - drop)
        bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", outer, -outer - drop)
        left:SetPoint("TOPRIGHT", frame, "TOPLEFT", -inner, inner - drop)
        left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -outer, -inner - drop)
        right:SetPoint("TOPLEFT", frame, "TOPRIGHT", inner, inner - drop)
        right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", outer, -inner - drop)
    end
end

function Skin:Shadow(frame)
    if shadows[frame] then return frame end
    local rings = {}
    for i, alpha in ipairs(SHADOW_STEPS) do
        local ring = {}
        for side = 1, 4 do
            local texture = unsnapped(frame:CreateTexture(nil, "BACKGROUND", nil, -8))
            texture:SetColorTexture(0, 0, 0, alpha)
            ring[side] = texture
        end
        rings[i] = ring
    end
    shadows[frame] = rings
    layoutShadow(frame, rings)
    return frame
end

-- Border widths and shadows depend on the pixel size; redo them when the UI
-- scale or display changes.
function Skin:RefreshGeometry()
    for frame, info in pairs(surfaces) do sizeEdges(frame, info.edges) end
    for frame, rings in pairs(shadows) do layoutShadow(frame, rings) end
end
engine:On("ScaleChanged", function() Skin:RefreshGeometry() end)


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
    for texture, info in pairs(textures) do
        if texture.IsForbidden and texture:IsForbidden() then textures[texture] = nil else paintTexture(texture, info) end
    end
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
    if engine.Media then engine.Media:Apply() end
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
        { type = "header", label = "Colors" },
        select("palette", "Palette",
            "The color family of AuroUI's windows, panels and frames. Every palette keeps white text readable."),
        select("accent", "Accent",
            "Highlights such as selected items and mover outlines. Class color follows this character."),
        { type = "header", label = "Text" },
        { type = "select", label = "Font",
          description = "The typeface of AuroUI's windows and text. Inter is the default; the Blizzard fonts are included.",
          choices = function() return engine.Media:GetFontChoices() end,
          get = function() return engine.Media:GetFontName() end,
          set = function(value) assert(engine.Media:SetFontName(value)) end },
        { type = "button", label = "Retry fonts",
          description = "Load AuroUI's fonts again after the game fell back to its own font on a cold start.",
          disabled = function() return engine.Media:CountFallbacks() == 0 end,
          disabledReason = "every font loaded",
          action = function() engine.Media:RetryFonts() end },
        { type = "header", label = "Surfaces" },
        { type = "range", label = "Surface opacity", min = Skin.MIN_OPACITY, max = 1, step = 0.05,
          description = "How opaque AuroUI backgrounds are. Text and gameplay colors are unchanged.",
          format = function(value) return math.floor(value * 100 + 0.5) .. "%" end,
          get = function() return Skin:Get("opacity") end,
          set = function(value) assert(Skin:Set("opacity", value)) end },
        { type = "header", label = "Reset" },
        { type = "button", label = "Reset appearance", confirm = true,
          description = "Return palette, accent, opacity and font to their defaults.",
          action = function()
              local saved = settings()
              if not saved then return end
              for key, value in pairs(Skin.defaults) do saved[key] = value end
              saved.font = nil
              Skin:Apply()
          end },
    }
end

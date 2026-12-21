-- Shared flat appearance. Changing the palette, accent, colors or opacity
-- repaints registered surfaces in place; it never changes frame geometry.
-- Values come from engine.Appearance, so a module with a custom appearance
-- gets its own role colors on the regions it owns.
local _, engine = ...
local Skin = {}
engine.Skin = Skin

local palettes = {
    -- The Aurochs theme's: charcoal warmed towards the art's browns.
    aurochs = {
        window  = { 0.065, 0.055, 0.045, 0.96 },
        surface = { 0.065, 0.055, 0.045, 1 },
        panel   = { 0.095, 0.08, 0.065, 1 },
        control = { 0.14, 0.12, 0.095, 1 },
        hover   = { 0.2, 0.17, 0.135, 1 },
        line    = { 0.23, 0.195, 0.155, 1 },
    },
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
    { value = "aurochs", label = "Aurochs" }, { value = "charcoal", label = "Charcoal" }, { value = "graphite", label = "Graphite" },
    { value = "obsidian", label = "Obsidian" }, { value = "slate", label = "Slate" },
    { value = "steel", label = "Steel" }, { value = "midnight", label = "Midnight" },
    { value = "forest", label = "Forest" }, { value = "crimson", label = "Crimson" },
    { value = "mocha", label = "Mocha" }, { value = "plum", label = "Plum" },
}
local accents = {
    gold   = { 1, 0.82, 0, 1 },   -- Blizzard's gold (NORMAL_FONT_COLOR)
    amber  = { 1, 0.75, 0.25, 1 }, -- the Flat theme's warmer gold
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
    { value = "gold", label = "Gold" }, { value = "amber", label = "Amber" },
    { value = "orange", label = "Orange" },
    { value = "red", label = "Red" }, { value = "rose", label = "Rose" },
    { value = "violet", label = "Violet" }, { value = "blue", label = "Blue" },
    { value = "cyan", label = "Cyan" }, { value = "teal", label = "Teal" },
    { value = "green", label = "Green" }, { value = "silver", label = "Silver" },
    { value = "class", label = "Class color" }, { value = "role", label = "Role color" },
    { value = "custom", label = "Custom color" },
}
Skin.accents = accents

local Appearance = engine.Appearance
Appearance.choices.palette = paletteChoices
Appearance.choices.accent = accentChoices

Skin.defaults = { palette = "aurochs", accent = "gold", opacity = 1 }
Skin.MIN_OPACITY = Appearance.MIN_OPACITY

-- Role colors for one appearance. The suite's set is Skin.colors: consumers
-- keep references to it, and Apply rewrites its contents rather than
-- replacing it.
local function rgb(hex)
    return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, 1 }
end

local function newRoles()
    local roles = {
        -- Status colors, the same in every palette: gains and ready (good),
        -- losses, warnings and "you" (bad), Blizzard's gold for coins and
        -- partial states (caution), quiet placeholders (dim), and silver for
        -- coins and the rare mark.
        good = rgb("40d060"), bad = rgb("e05050"), caution = rgb("ffd100"), dim = rgb("808080"),
        silver = rgb("c0c0c0"),
        border = { 0, 0, 0, 1 },
        text = { 1, 1, 1, 1 },
        muted = { 0.6, 0.6, 0.6, 1 },
        accent = { 1, 0.82, 0, 1 },
        -- Button labels: the accent in the Aurochs theme (gold, as Blizzard's
        -- buttons), plain text in Flat.
        button = { 1, 1, 1, 1 },
        -- Problems the player should notice (overlapping frames in the layout editor).
        warning = { 1, 0.55, 0.2, 1 },
        -- Settings and editor windows stay fully opaque whatever the surface opacity.
        opaque = { 0.05, 0.05, 0.05, 1 },
    }
    for role, color in pairs(palettes.charcoal) do roles[role] = { color[1], color[2], color[3], color[4] } end
    return roles
end
local colors = newRoles()
Skin.colors = colors

local function classAccent()
    local _, token = UnitClass("player")
    local color = type(token) == "string" and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    if type(color) == "table" and type(color.r) == "number" then
        return { color.r, color.g, color.b, 1 }
    end
    return accents.gold
end

-- The role accent: the group role when one is assigned, otherwise the
-- specialization's. Blue for tanks, green for healers, red for damage.
local ROLE_ACCENTS = { TANK = "blue", HEALER = "green", DAMAGER = "red" }
local function readRole(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, role = pcall(fn, ...)
    if ok and not engine.IsSecret(role) and type(role) == "string" and ROLE_ACCENTS[role] then return role end
end

local function playerRole()
    local role = readRole(UnitGroupRolesAssigned, "player")
    if role then return role end
    local specialization = engine.Spec.API.specialization()
    if not specialization then return end
    local ok, spec = pcall(specialization)
    if ok and not engine.IsSecret(spec) and type(spec) == "number" then
        local info = _G.C_SpecializationInfo
        return readRole(_G.GetSpecializationRole or (type(info) == "table" and info.GetSpecializationRole), spec)
    end
end
Skin.PlayerRole = playerRole

local function roleAccent()
    local role = playerRole()
    return role and accents[ROLE_ACCENTS[role]] or accents.gold
end

local function fill(roles, owner)
    local palette = palettes[Appearance:Get(owner, "palette")]
    local opacity = Appearance:Get(owner, "opacity")
    for role, color in pairs(palette) do
        local target = roles[role]
        target[1], target[2], target[3], target[4] = color[1], color[2], color[3], color[4] * opacity
    end
    local window = palette.window
    roles.opaque[1], roles.opaque[2], roles.opaque[3] = window[1], window[2], window[3]
    local name = Appearance:Get(owner, "accent")
    local accent = name == "class" and classAccent() or name == "role" and roleAccent()
        or name == "custom" and Appearance:Get(owner, "accentColor") or accents[name]
    local target = roles.accent
    target[1], target[2], target[3], target[4] = accent[1], accent[2], accent[3], 1
    local label = Appearance:Get(nil, "theme") == "aurochs" and target or roles.text
    roles.button[1], roles.button[2], roles.button[3], roles.button[4] = label[1], label[2], label[3], 1
    local border = Appearance:Get(owner, "borderColor")
    roles.border[1], roles.border[2], roles.border[3] = border[1], border[2], border[3]
    return roles
end

-- Role colors for modules with a custom appearance, rebuilt on every Apply.
local ownerRoles = {}
local customActive = false

-- The role colors in effect for a region: its owner's, or the suite's.
local function rolesFor(region)
    if not customActive then return colors end
    local owner = Appearance:CustomOwner(region)
    if not owner then return colors end
    local roles = ownerRoles[owner]
    if not roles then
        roles = fill(newRoles(), owner)
        ownerRoles[owner] = roles
    end
    return roles
end

-- A module's role colors (the suite's when it has no custom appearance), for
-- surfaces a module paints itself.
function Skin:GetColors(owner)
    if owner and Appearance:IsCustom(owner) then
        local roles = ownerRoles[owner]
        if not roles then
            roles = fill(newRoles(), owner)
            ownerRoles[owner] = roles
        end
        return roles
    end
    return colors
end

local surfaces = setmetatable({}, { __mode = "k" })
local texts = setmetatable({}, { __mode = "k" })
local textures = setmetatable({}, { __mode = "k" })
local shadows = setmetatable({}, { __mode = "k" })
local listeners = {}
local warned

function Skin:IsChoice(key, value)
    return (key == "palette" or key == "accent" or key == "opacity") and Appearance:IsChoice(key, value)
end

-- A suite value (or owner's, when given).
function Skin:Get(key, owner)
    return Appearance:Get(owner, key)
end

function Skin:Set(key, value)
    return Appearance:Set(nil, key, value)
end

-- Textures are drawn without pixel snapping so a 1px edge stays exactly one
-- physical pixel wherever the frame sits.
local function unsnapped(texture)
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
    if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
    return texture
end

local function paintTexture(texture, info)
    local color = rolesFor(texture)[info.role]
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

-- Stops keeping a texture in step with the palette (its owner colors it).
function Skin:Unbind(texture)
    textures[texture] = nil
    return texture
end

local function sizeEdges(frame, edges)
    local size = engine.Pixel:Px(1, frame)
    edges[1]:SetHeight(size); edges[2]:SetHeight(size)
    edges[3]:SetWidth(size); edges[4]:SetWidth(size)
end

-- Gives any frame a flat fill and an exact 1px border. `fill` and `border`
-- are role names from Skin.colors; calling it again changes the roles (for
-- hover and pressed states) without creating anything new.
function Skin:Flat(frame, fillRole, border)
    fillRole, border = fillRole or "surface", border or "border"
    assert(colors[fillRole] and colors[border], "AuroEngine: unknown skin role.")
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
    info.fill, info.border = fillRole, border
    sizeEdges(frame, info.edges)
    self:Texture(info.background, fillRole, info.fillAlpha)
    if info.borderColor then
        local c = info.borderColor
        for _, edge in ipairs(info.edges) do edge:SetColorTexture(c[1], c[2], c[3], c[4]) end
    else
        for _, edge in ipairs(info.edges) do self:Texture(edge, border) end
    end
    return frame
end

-- Shows or hides what Skin:Flat and Skin:Shadow drew on a frame, for a
-- skin a module lays over Blizzard's frames and takes off live.
function Skin:SetSurfaceShown(frame, shown)
    local info = surfaces[frame]
    if info then
        info.background:SetShown(shown)
        for _, edge in ipairs(info.edges) do edge:SetShown(shown) end
    end
    for _, ring in ipairs(shadows[frame] or {}) do
        for _, side in ipairs(ring) do side:SetShown(shown) end
    end
end

-- Paints a Flat frame's border in a gameplay color (class, reaction, item
-- quality); nil gives it back its role color, kept in step with the palette.
function Skin:SetBorderColor(frame, r, g, b, a)
    local info = surfaces[frame]
    if not info then return end
    if r == nil then
        info.borderColor = nil
        for _, edge in ipairs(info.edges) do self:Texture(edge, info.border) end
        return
    end
    local c = info.borderColor or {}
    c[1], c[2], c[3], c[4] = r, g, b, a or 1
    info.borderColor = c
    for _, edge in ipairs(info.edges) do
        textures[edge] = nil
        edge:SetColorTexture(c[1], c[2], c[3], c[4])
    end
end

-- The fill's opacity, overriding the palette's surface opacity (nil: the
-- palette's), for surfaces that must stay readable.
function Skin:SetFillAlpha(frame, alpha)
    local info = surfaces[frame]
    if not info then return end
    info.fillAlpha = alpha
    self:Texture(info.background, info.fill, alpha)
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
        right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", outer, -outer - drop)
    end
end

function Skin:Shadow(frame)
    if shadows[frame] then return frame end
    -- Floating surfaces (windows, menus) wear the theme's iron rim too.
    if engine.Theme then engine.Theme:Rim(frame) end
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

local function paintText(fontString, role)
    local color = rolesFor(fontString)[role]
    fontString:SetTextColor(color[1], color[2], color[3], color[4])
end

-- A role's color as a "|cffrrggbb" text escape, for colored words in text.
function Skin:Hex(role)
    local c = assert(colors[role], "AuroEngine: unknown skin role.")
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
        math.floor(c[3] * 255 + 0.5))
end

-- A role's color as r, g, b.
function Skin:RGB(role)
    local c = assert(colors[role], "AuroEngine: unknown skin role.")
    return c[1], c[2], c[3]
end

function Skin:Text(fontString, role)
    role = role or "text"
    assert(colors[role], "AuroEngine: unknown skin role.")
    texts[fontString] = role
    paintText(fontString, role)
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
    if engine.settings and not warned then
        local invalid = Appearance:InvalidSuiteKeys()
        if #invalid > 0 then
            warned = true
            print("AuroUI: the saved appearance is invalid (" .. table.concat(invalid, ", ")
                .. "); defaults are shown until you choose again.")
        end
    end
    fill(colors, nil)
    for owner in pairs(ownerRoles) do ownerRoles[owner] = nil end
    customActive = Appearance:AnyCustom()
    for texture, info in pairs(textures) do
        if texture.IsForbidden and texture:IsForbidden() then textures[texture] = nil else paintTexture(texture, info) end
    end
    for fontString, role in pairs(texts) do
        if fontString.IsForbidden and fontString:IsForbidden() then texts[fontString] = nil else paintText(fontString, role) end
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

-- Repaints when the player's role changes and a role accent is in use.
local lastRole
local roleWatch = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_SPECIALIZATION_CHANGED", "PLAYER_ROLES_ASSIGNED", "GROUP_ROSTER_UPDATE" }) do
    pcall(roleWatch.RegisterEvent, roleWatch, event)
end
roleWatch:SetScript("OnEvent", function()
    local role = playerRole()
    if role == lastRole then return end
    lastRole = role
    if engine.settings and (Appearance:Get(nil, "accent") == "role" or customActive) then Skin:Apply() end
end)

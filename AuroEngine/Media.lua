-- Shared media: fonts, bar textures, the type scale, and the media options
-- (number font, outline, shadow, bar text contrast, bar background, icon zoom
-- and cooldown sweep). Fonts, textures and their licenses come from EverSuit's
-- EverCore (same author); see Media/Fonts/SOURCES.txt. Everything bundled is
-- registered with LibSharedMedia, and anything another addon registers there
-- can be chosen too.
--
-- Text, bars, icons and cooldowns styled through Media are tracked weakly and
-- repaint live when a choice changes. Values come from engine.Appearance, so
-- a module with a custom appearance gets its own fonts and textures.
local addonName, engine = ...

local Media = {}
engine.Media = Media
local Appearance = engine.Appearance

local ROOT = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
local FONT_PATH, TEXTURE_PATH = ROOT .. "Fonts\\", ROOT .. "Textures\\"
Media.ICON_PATH = ROOT .. "Icons\\"

-- Blizzard's fonts first: they are the defaults (wide names fit without
-- cutting), and the game's own font keeps localized clients' glyphs.
local GAME_FONT = type(STANDARD_TEXT_FONT) == "string" and STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
Media.fonts = {
    { value = "Friz Quadrata", label = "Blizzard Friz Quadrata", path = GAME_FONT },
    { value = "Arial Narrow", label = "Blizzard Arial Narrow", path = "Fonts\\ARIALN.TTF" },
    { value = "Inter", label = "Inter", path = FONT_PATH .. "Inter-Regular.ttf" },
    { value = "Lato", label = "Lato", path = FONT_PATH .. "Lato-Regular.ttf" },
    { value = "Fira Sans", label = "Fira Sans", path = FONT_PATH .. "FiraSans-Regular.ttf" },
    { value = "PT Sans Narrow", label = "PT Sans Narrow", path = FONT_PATH .. "PT_Sans-Narrow-Web-Regular.ttf" },
    { value = "Barlow Condensed", label = "Barlow Condensed", path = FONT_PATH .. "BarlowCondensed-SemiBold.ttf" },
    { value = "Titillium Web", label = "Titillium Web", path = FONT_PATH .. "TitilliumWeb-SemiBold.ttf" },
    { value = "Bebas Neue", label = "Bebas Neue", path = FONT_PATH .. "BebasNeue-Regular.ttf" },
    { value = "Silkscreen", label = "Silkscreen", path = FONT_PATH .. "Silkscreen-Regular.ttf" },
}
Media.textures = {
    { value = "Auro Smooth", label = "Auro Smooth", path = TEXTURE_PATH .. "Smooth.tga" },
    { value = "Auro Gloss", label = "Auro Gloss", path = TEXTURE_PATH .. "Gloss.tga" },
    { value = "Auro Silk", label = "Auro Silk", path = TEXTURE_PATH .. "Silk.tga" },
    { value = "Auro Bevel", label = "Auro Bevel", path = TEXTURE_PATH .. "Bevel.tga" },
    { value = "Auro Brushed", label = "Auro Brushed", path = TEXTURE_PATH .. "Brushed.tga" },
    { value = "Fine Dots", label = "Fine Dots", path = TEXTURE_PATH .. "FineDots.tga" },
    { value = "Fine Stripes", label = "Fine Stripes", path = TEXTURE_PATH .. "FineStripes.tga" },
    { value = "Solid", label = "Solid", path = "Interface\\Buttons\\WHITE8X8" },
    { value = "Blizzard Status Bar", label = "Blizzard Status Bar", path = "Interface\\TargetingFrame\\UI-StatusBar" },
    { value = "Blizzard Raid Health", label = "Blizzard Raid Health", path = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" },
}
Media.defaultFont = Appearance.defaults.font
Media.defaultTexture = Appearance.defaults.texture

Media.outlineChoices = {
    { value = "auto", label = "Module default" },
    { value = "none", label = "None" },
    { value = "outline", label = "Thin outline" },
    { value = "thick", label = "Thick outline" },
    { value = "mono", label = "Monochrome (pixel fonts)" },
}
Media.shadowChoices = {
    { value = "auto", label = "Only without an outline" },
    { value = "on", label = "Always" },
    { value = "off", label = "Never" },
}
Media.contrastChoices = {
    { value = "off", label = "Off" },
    { value = "adaptive", label = "Adaptive black/white text" },
    { value = "auto", label = "Adaptive background" },
}
Media.barBackgroundChoices = {
    { value = "flat", label = "Flat color" },
    { value = "texture", label = "Bar texture, darkened" },
}
local OUTLINE_FLAGS = { none = "", outline = "OUTLINE", thick = "THICKOUTLINE", mono = "OUTLINE,MONOCHROME" }

-- Type scale in UI units: every piece of engine text uses one of these.
Media.type = { small = 9, body = 11, label = 12, heading = 13, title = 16 }

local catalog = { font = {}, statusbar = {} }
for _, font in ipairs(Media.fonts) do catalog.font[font.value] = font end
for _, texture in ipairs(Media.textures) do catalog.statusbar[texture.value] = texture end

local function sharedMedia()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

local function samePath(a, b)
    return type(a) == "string" and type(b) == "string"
        and a:lower():gsub("/", "\\") == b:lower():gsub("/", "\\")
end

-- The bundled entries in order, then whatever else LibSharedMedia lists that
-- is not the same file under another name.
local function choices(mediaType, defaultName)
    local result, names, paths = {}, {}, {}
    for _, entry in ipairs(mediaType == "font" and Media.fonts or Media.textures) do
        result[#result + 1] = { value = entry.value,
            label = entry.label .. (entry.value == defaultName and " (default)" or "") }
        names[entry.value], paths[#paths + 1] = true, entry.path
    end
    local lsm = sharedMedia()
    if lsm then
        local extra = {}
        for _, name in ipairs(lsm:List(mediaType) or {}) do
            if type(name) == "string" and not names[name] then
                local path = lsm:Fetch(mediaType, name, true)
                local duplicate = false
                for _, known in ipairs(paths) do
                    if samePath(path, known) then duplicate = true; break end
                end
                if path and not duplicate then
                    names[name] = true
                    extra[#extra + 1] = { value = name, label = name }
                end
            end
        end
        table.sort(extra, function(a, b) return a.label:lower() < b.label:lower() end)
        for _, entry in ipairs(extra) do result[#result + 1] = entry end
    end
    return result
end

function Media:GetFontChoices() return choices("font", self.defaultFont) end
function Media:GetTextureChoices() return choices("statusbar", self.defaultTexture) end
function Media:GetNumberFontChoices()
    local result = { { value = "same", label = "Same as font" } }
    for _, choice in ipairs(choices("font", Appearance.defaults.numberFont)) do result[#result + 1] = choice end
    return result
end

Appearance.choices.font = function() return Media:GetFontChoices() end
Appearance.choices.numberFont = function() return Media:GetNumberFontChoices() end
Appearance.choices.texture = function() return Media:GetTextureChoices() end
Appearance.choices.outline = Media.outlineChoices
Appearance.choices.shadow = Media.shadowChoices
Appearance.choices.contrast = Media.contrastChoices
Appearance.choices.barBackground = Media.barBackgroundChoices

function Media:IsFont(name)
    return type(name) == "string" and (catalog.font[name] ~= nil or Appearance:IsChoice("font", name))
end

-- Resolving names to files ----------------------------------------------------------

local missing = {}
local function resolve(mediaType, name, defaultName)
    local entry = catalog[mediaType][name]
    if entry then return entry.path end
    local lsm = sharedMedia()
    local path = lsm and type(name) == "string" and lsm:Fetch(mediaType, name, true)
    if path then
        missing[mediaType .. ":" .. name] = nil
        return path
    end
    local key = mediaType .. ":" .. tostring(name)
    if not missing[key] then
        missing[key] = true
        engine.Log:Warn(addonName, "media.missing", "The " .. (mediaType == "font" and "font" or "bar texture")
            .. " '" .. tostring(name) .. "' is not available; using " .. defaultName
            .. " until its addon registers it. The saved choice is kept.")
    end
    return catalog[mediaType][defaultName].path
end

-- The font name in effect (for owner, a module name, when given).
function Media:GetFontName(owner)
    return Appearance:Get(owner, "font")
end

function Media:GetFont(name, owner)
    return resolve("font", name or self:GetFontName(owner), self.defaultFont)
end

function Media:GetTexture(name, owner)
    return resolve("statusbar", name or Appearance:Get(owner, "texture"), self.defaultTexture)
end

function Media:Size(size)
    if type(size) == "string" then return self.type[size] or self.type.label end
    return size or self.type.label
end

-- Loading ------------------------------------------------------------------------
-- A cold client start can reject an addon font it has not streamed in yet; the
-- same file works a moment later. Retry a few times, then fall back to the
-- client's font and note it in the diagnostics log.
local RETRY_DELAYS = { 0.5, 2, 5 }
local tracked = setmetatable({}, { __mode = "k" })
local barText = setmetatable({}, { __mode = "k" })
local retry = { attempt = 0 }
local reported = {}
local loader

local function tryDirect(object, path, size, flags)
    local ok, result = pcall(object.SetFont, object, path, size, flags)
    if not ok then return false, engine.SafeString(result, "restricted error") end
    if result == false then return false, "font was rejected" end
    if result == nil and object.GetFont then
        local applied = object:GetFont()
        if applied ~= nil and not samePath(applied, path) then return false, "font was not applied" end
    end
    return true
end

local function try(object, path, size, flags)
    local ok, reason = tryDirect(object, path, size, flags)
    if ok then return true end
    -- Some clients load a cold custom font only after an edit box asks for it.
    if not loader then
        loader = CreateFrame("EditBox", nil, UIParent)
        if loader.SetAutoFocus then loader:SetAutoFocus(false) end
        loader:Hide()
    end
    if not tryDirect(loader, path, size, flags) then return false, reason end
    return tryDirect(object, path, size, flags)
end

local function scheduleRetry()
    if retry.pending then return true end
    if retry.attempt >= #RETRY_DELAYS or not (C_Timer and C_Timer.After) then return false end
    retry.attempt = retry.attempt + 1
    retry.pending = true
    C_Timer.After(RETRY_DELAYS[retry.attempt], function()
        retry.pending = nil
        Media:Apply()
    end)
    return true
end

-- Relative luminance and the readable black or white on a background (WCAG).
function Media:RelativeLuminance(r, g, b)
    local function linear(channel)
        if channel <= 0.04045 then return channel / 12.92 end
        return ((channel + 0.055) / 1.055) ^ 2.4
    end
    return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
end

function Media:GetContrastColor(r, g, b)
    local luminance = self:RelativeLuminance(r, g, b)
    local shade = (luminance + 0.05) / 0.05 >= 1.05 / (luminance + 0.05) and 0 or 1
    return shade, shade, shade
end

local function shadowFor(object, owner, flags, adaptive)
    local entry = tracked[object]
    -- A fixed style keeps its own shadow: one UI unit, as Blizzard's fonts.
    if entry and entry.fixed then return entry.shadow and 1 or 0 end
    local mode = Appearance:Get(owner, "shadow")
    local shadowed = mode == "on" or (mode ~= "off" and (adaptive or not flags:find("OUTLINE", 1, true)))
    local size = shadowed and engine.Pixel:Px(1, object) or 0
    return size
end

local function applyBarText(object, owner)
    local entry = barText[object]
    if not entry then return end
    local adaptive = Appearance:Get(owner, "contrast") == "adaptive" and not entry.preserve
    local r, g, b = entry.r, entry.g, entry.b
    if adaptive then r, g, b = Media:GetContrastColor(entry.br, entry.bg, entry.bb) end
    object:SetTextColor(r, g, b)
    local _, _, flags = object:GetFont()
    local size = shadowFor(object, owner, flags or "", adaptive)
    local ink = adaptive and 1 - r or 0
    if object.SetShadowColor then object:SetShadowColor(ink, ink, ink, 1) end
    if object.SetShadowOffset then object:SetShadowOffset(size, -size) end
end

local function apply(object, entry)
    if object.IsForbidden and object:IsForbidden() then
        tracked[object] = nil
        return
    end
    local owner = Appearance:CustomOwner(object)
    local name = entry.name
    if not name and entry.number then
        local numberFont = Appearance:Get(owner, "numberFont")
        if numberFont ~= "same" then name = numberFont end
    end
    local gameFont = type(STANDARD_TEXT_FONT) == "string" and STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    local path = entry.game and gameFont or Media:GetFont(name, owner)
    local size = Media:Size(entry.size)
    local flags = entry.fixed and entry.flags or OUTLINE_FLAGS[Appearance:Get(owner, "outline")] or entry.flags
    if try(object, path, size, flags) then
        object.auroFallback = nil
    else
        object.auroFallback = path
        if not reported[path] and not scheduleRetry() then
            reported[path] = true
            engine.Log:Warn(addonName, "media.font", "Could not load the font " .. path
                .. "; using the game's font. New font files can need a full client restart.")
        end
        pcall(object.SetFont, object, gameFont, size, flags)
    end
    local shadow = shadowFor(object, owner, flags, false)
    if object.SetShadowColor then object:SetShadowColor(0, 0, 0, 1) end
    if object.SetShadowOffset then object:SetShadowOffset(shadow, -shadow) end
    applyBarText(object, owner)
end

-- Sets a font string (or edit box) in the AuroUI font. size is a type role
-- ("label", "title", ...) or a number of UI units; flags are the module's
-- own outline ("" or "OUTLINE"), used while Text outline is Module default;
-- name pins a specific font.
function Media:SetFont(object, size, flags, name)
    local entry = { size = size or "label", flags = flags or "", name = name }
    tracked[object] = entry
    apply(object, entry)
    return object
end

-- A fixed text style that ignores the Appearance font, outline and shadow
-- choices (unit frames' Text style): name pins a font (nil: the game's own
-- font, STANDARD_TEXT_FONT), flags the outline, shadow a one-unit shadow.
-- Still tracked, so a cold font load retries and bar text contrast applies.
function Media:SetFixedFont(object, size, flags, name, shadow)
    local entry = { size = size or "label", flags = flags or "", name = name, game = name == nil,
        fixed = true, shadow = shadow and true or false }
    tracked[object] = entry
    apply(object, entry)
    return object
end

-- SetFont for numbers (cooldowns, counts, health values): uses the number
-- font when one is chosen.
function Media:SetNumberFont(object, size, flags)
    local entry = { size = size or "label", flags = flags or "OUTLINE", number = true }
    tracked[object] = entry
    apply(object, entry)
    return object
end

-- Colors text drawn over a bar. br, bg, bb: the bar's fill color; r, g, b: the
-- text color. With Bar text contrast set to adaptive, the text turns black or
-- white for the fill instead (preserve keeps r, g, b, for warnings). Give
-- addon-owned colors only, never restricted health values.
function Media:SetBarTextColor(object, br, bg, bb, r, g, b, preserve)
    local entry = barText[object] or {}
    barText[object] = entry
    entry.br, entry.bg, entry.bb = br, bg, bb
    entry.r, entry.g, entry.b, entry.preserve = r or 1, g or 1, b or 1, preserve
    applyBarText(object, Appearance:CustomOwner(object))
end

-- Stops SetBarTextColor's contrast repaints for text whose color the
-- caller now sets itself; its font stays tracked.
function Media:ClearBarTextColor(object)
    barText[object] = nil
end

-- The Bar text contrast choice in effect for a region ("off", "adaptive" or
-- "auto": adaptive background, which unit and group frames draw themselves).
function Media:GetContrast(region)
    return Appearance:Get(Appearance:CustomOwner(region), "contrast")
end

-- Bars, icons and cooldowns ----------------------------------------------------------

local bars = setmetatable({}, { __mode = "k" })
local barBackgrounds = setmetatable({}, { __mode = "k" })
local icons = setmetatable({}, { __mode = "k" })
local cooldowns = setmetatable({}, { __mode = "k" })
local swipeHooked = setmetatable({}, { __mode = "k" })
local swipeApplying = setmetatable({}, { __mode = "k" })

local function unsnapped(texture)
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
    if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
end

local function applyBar(bar)
    local r, g, b, a
    if bar.GetStatusBarColor then r, g, b, a = bar:GetStatusBarColor() end
    bar:SetStatusBarTexture(Media:GetTexture(nil, Appearance:CustomOwner(bar)))
    if type(r) == "number" then bar:SetStatusBarColor(r, g, b, a) end
    local texture = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    if texture then unsnapped(texture) end
end

-- Draws a status bar with the chosen bar texture, kept up to date.
function Media:StyleStatusBar(bar)
    bars[bar] = true
    applyBar(bar)
    return bar
end

function Media:CreateStatusBar(parent)
    return self:StyleStatusBar(CreateFrame("StatusBar", nil, parent))
end

-- True when bars in region draw their texture in the empty part as well.
function Media:TexturedBarBackground(region)
    return Appearance:Get(Appearance:CustomOwner(region), "barBackground") == "texture"
end

local function paintBackground(texture, r, g, b, a)
    if Media:TexturedBarBackground(texture) then
        texture:SetTexture(Media:GetTexture(nil, Appearance:CustomOwner(texture)))
        texture:SetTexCoord(0, 1, 0, 1)
        texture:SetVertexColor(r, g, b, a or 1)
    else
        texture:SetColorTexture(r, g, b, a or 1)
        texture:SetVertexColor(1, 1, 1, 1)
    end
    unsnapped(texture)
end

-- Paints a bar's background (its empty part) in r, g, b, a: flat, or the bar
-- texture tinted to that color, as Bar background says. Callers pass the
-- same dark color either way; it is remembered and repainted on changes.
function Media:SetBarBackground(texture, r, g, b, a)
    local entry = barBackgrounds[texture] or {}
    barBackgrounds[texture] = entry
    entry[1], entry[2], entry[3], entry[4] = r, g, b, a or 1
    paintBackground(texture, r, g, b, a)
    return texture
end

local function applyIcon(texture)
    local zoom = Appearance:Get(Appearance:CustomOwner(texture), "iconZoom") / 100
    texture:SetTexCoord(zoom, 1 - zoom, zoom, 1 - zoom)
end

-- Crops an icon by Icon zoom (8% hides Blizzard's grey icon border).
function Media:CropIcon(texture)
    icons[texture] = true
    applyIcon(texture)
    return texture
end

-- True when the client knows the atlas (always, when it cannot say).
function Media:HasAtlas(atlas)
    if type(atlas) ~= "string" then return false end
    if type(C_Texture) ~= "table" or type(C_Texture.GetAtlasInfo) ~= "function" then return true end
    local ok, info = pcall(C_Texture.GetAtlasInfo, atlas)
    return not ok or info ~= nil
end

local function swipeAlpha(cooldown)
    return Appearance:Get(Appearance:CustomOwner(cooldown), "cooldownSwipe") / 100
end

local function applySwipe(cooldown)
    local r, g, b = 0, 0, 0
    if cooldown.GetSwipeColor then
        local cr, cg, cb = cooldown:GetSwipeColor()
        if type(cr) == "number" then r, g, b = cr, cg, cb end
    end
    swipeApplying[cooldown] = true
    cooldown:SetSwipeColor(r, g, b, swipeAlpha(cooldown))
    swipeApplying[cooldown] = nil
end

-- Applies Cooldown sweep darkness. Colors Blizzard sets later (the red
-- loss-of-control sweep) keep their hue but use this opacity.
function Media:StyleCooldown(cooldown)
    if not (cooldown and cooldown.SetSwipeColor) then return cooldown end
    if not swipeHooked[cooldown] and hooksecurefunc then
        swipeHooked[cooldown] = true
        hooksecurefunc(cooldown, "SetSwipeColor", function(self, r, g, b)
            if swipeApplying[self] or not cooldowns[self] then return end
            swipeApplying[self] = true
            self:SetSwipeColor(r or 0, g or 0, b or 0, swipeAlpha(self))
            swipeApplying[self] = nil
        end)
    end
    cooldowns[cooldown] = true
    applySwipe(cooldown)
    return cooldown
end

-- Stops live updates for a region handed back to Blizzard.
function Media:Untrack(object)
    tracked[object], barText[object], bars[object], barBackgrounds[object] = nil, nil, nil, nil
    icons[object], cooldowns[object] = nil, nil
end

-- Repainting ---------------------------------------------------------------------

local function each(list, fn, ...)
    for object, value in pairs(list) do
        if object.IsForbidden and object:IsForbidden() then
            list[object] = nil
        else
            local ok, failure = pcall(fn, object, value, ...)
            if not ok then
                list[object] = nil
                engine:ReportError(addonName, "media.apply", "AuroEngine: could not restyle media: " .. tostring(failure))
            end
        end
    end
end

-- Re-applies every tracked font, bar, icon and cooldown.
function Media:Apply()
    each(tracked, apply)
    each(bars, applyBar)
    each(barBackgrounds, function(texture, c) paintBackground(texture, c[1], c[2], c[3], c[4]) end)
    each(icons, applyIcon)
    each(cooldowns, applySwipe)
end

function Media:RetryFonts()
    retry.attempt = 0
    for path in pairs(reported) do reported[path] = nil end
    self:Apply()
end

function Media:CountFallbacks()
    local count = 0
    for object in pairs(tracked) do
        if object.auroFallback then count = count + 1 end
    end
    return count
end

function Media:SetFontName(name)
    if not engine.settings then return nil, "Settings are not initialized." end
    if not Appearance:IsChoice("font", name) then return nil, tostring(name) .. " is not an available font." end
    local ok, problem = Appearance:Set(nil, "font", name)
    if not ok then return nil, problem end
    engine:Fire("MediaChanged", "font", name)
    return true
end

-- LibSharedMedia ---------------------------------------------------------------------

local repaintPending
local function repaintSoon()
    if repaintPending then return end
    repaintPending = true
    local function run()
        repaintPending = nil
        Media:Apply()
        engine:Fire("MediaChanged", "registered")
    end
    if C_Timer and C_Timer.After then C_Timer.After(0, run) else run() end
end

function Media:RegisterShared()
    local lsm = sharedMedia()
    if not lsm or self.shared then return end
    self.shared = true
    -- A file added since the client started is unknown until a restart, and
    -- LibSharedMedia reports it as an error; AuroUI's own list still has it.
    local known = C_UIFileAsset and C_UIFileAsset.IsKnownFile
    local function share(mediaType, entry)
        if entry.path:find(ROOT, 1, true) ~= 1 then return end
        if known and not known(entry.path) then return end
        pcall(lsm.Register, lsm, mediaType, entry.value, entry.path)
    end
    for _, font in ipairs(self.fonts) do share("font", font) end
    for _, texture in ipairs(self.textures) do share("statusbar", texture) end
    -- A provider registering a saved choice late repaints what used the fallback.
    lsm.RegisterCallback(self, "LibSharedMedia_Registered", function(_, mediaType)
        if mediaType == "font" or mediaType == "statusbar" then repaintSoon() end
    end)
end
Media:RegisterShared()

-- Ask the client to load the bundled fonts while addons are still loading.
if type(CreateFont) == "function" then
    for index, font in ipairs(Media.fonts) do
        if font.path:find(ROOT, 1, true) == 1 then
            local ok, object = pcall(CreateFont, "AuroEngineFontPreload" .. index)
            if ok and object and object.SetFont then pcall(object.SetFont, object, font.path, 12, "") end
        end
    end
end

-- Shared media: the bundled fonts, the type scale and safe font loading.
-- Fonts and their licenses come from EverSuit's EverCore (same author); see
-- Media/Fonts/SOURCES.txt. Text set through Media:SetFont follows the chosen
-- font live. Bar textures and the other media options arrive in M3b.
local addonName, engine = ...

local Media = {}
engine.Media = Media

local FONT_PATH = "Interface\\AddOns\\" .. addonName .. "\\Media\\Fonts\\"
Media.ICON_PATH = "Interface\\AddOns\\" .. addonName .. "\\Media\\Icons\\"

Media.fonts = {
    { value = "Inter", label = "Inter", path = FONT_PATH .. "Inter-Regular.ttf" },
    { value = "Lato", label = "Lato", path = FONT_PATH .. "Lato-Regular.ttf" },
    { value = "Fira Sans", label = "Fira Sans", path = FONT_PATH .. "FiraSans-Regular.ttf" },
    { value = "PT Sans Narrow", label = "PT Sans Narrow", path = FONT_PATH .. "PT_Sans-Narrow-Web-Regular.ttf" },
    { value = "Barlow Condensed", label = "Barlow Condensed", path = FONT_PATH .. "BarlowCondensed-SemiBold.ttf" },
    { value = "Titillium Web", label = "Titillium Web", path = FONT_PATH .. "TitilliumWeb-SemiBold.ttf" },
    { value = "Bebas Neue", label = "Bebas Neue", path = FONT_PATH .. "BebasNeue-Regular.ttf" },
    { value = "Silkscreen", label = "Silkscreen", path = FONT_PATH .. "Silkscreen-Regular.ttf" },
    { value = "Friz Quadrata", label = "Blizzard Friz Quadrata", path = "Fonts\\FRIZQT__.TTF" },
    { value = "Arial Narrow", label = "Blizzard Arial Narrow", path = "Fonts\\ARIALN.TTF" },
}
Media.defaultFont = "Inter"

-- Type scale in UI units: every piece of engine text uses one of these.
Media.type = { small = 9, body = 11, label = 12, heading = 13, title = 16 }

local byName = {}
for _, font in ipairs(Media.fonts) do byName[font.value] = font end

function Media:IsFont(name)
    return byName[name] ~= nil
end

function Media:GetFontChoices()
    local result = {}
    for i, font in ipairs(self.fonts) do
        result[i] = { value = font.value, label = font.label .. (font.value == self.defaultFont and " (default)" or "") }
    end
    return result
end

-- The chosen font's name; an unknown saved name shows the default without
-- overwriting the saved value.
function Media:GetFontName()
    local saved = engine.settings and engine.settings.appearance and engine.settings.appearance.font
    if byName[saved] then return saved end
    return self.defaultFont
end

function Media:GetFont(name)
    local font = byName[name or self:GetFontName()] or byName[self.defaultFont]
    return font.path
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
local retry = { attempt = 0 }
local reported = {}
local loader

local function samePath(a, b)
    return type(a) == "string" and a:lower():gsub("/", "\\") == b:lower():gsub("/", "\\")
end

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

local function apply(object, entry)
    if object.IsForbidden and object:IsForbidden() then
        tracked[object] = nil
        return
    end
    local path = Media:GetFont(entry.name)
    local size = Media:Size(entry.size)
    if try(object, path, size, entry.flags) then
        object.auroFallback = nil
        return
    end
    object.auroFallback = path
    if not reported[path] and not scheduleRetry() then
        reported[path] = true
        engine.Log:Warn(addonName, "media.font", "Could not load the font " .. path
            .. "; using the game's font. New font files can need a full client restart.")
    end
    local fallback = type(STANDARD_TEXT_FONT) == "string" and STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    pcall(object.SetFont, object, fallback, size, entry.flags)
end

-- Sets a font string (or edit box) in the AuroUI font. size is a type role
-- ("label", "title", ...) or a number of UI units; name pins a specific font.
function Media:SetFont(object, size, flags, name)
    local entry = { size = size or "label", flags = flags or "", name = name }
    tracked[object] = entry
    apply(object, entry)
    return object
end

-- Re-applies every tracked font (after the font choice changes, or a retry).
function Media:Apply()
    for object, entry in pairs(tracked) do apply(object, entry) end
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
    if not byName[name] then return nil, tostring(name) .. " is not an AuroUI font." end
    engine.settings.appearance.font = name
    self:Apply()
    engine:Fire("MediaChanged", "font", name)
    return true
end

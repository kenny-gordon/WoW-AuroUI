-- The appearance model: every visual choice (palette, accent, colors, fonts,
-- text style, bar textures, icons, opacity, theme art) is one key with a default and a
-- validator. The suite values live in the profile's `appearance`; a module
-- that opts in (RegisterModule `appearance = true`) can instead use its own
-- custom values, kept in the profile's `moduleAppearance[module]`.
--
-- Regions belong to a module through Appearance:SetOwner (or the handle's
-- SetAppearanceOwner); children inherit their parent's owner. Skin and Media
-- read every value through Appearance:Get(owner, key), so a module's frames
-- follow its custom look and everything else follows the suite.
local _, engine = ...

local Appearance = {}
engine.Appearance = Appearance

local function isColor(value)
    if type(value) ~= "table" then return false end
    for i = 1, 3 do
        local channel = value[i]
        if type(channel) ~= "number" or channel ~= channel or channel < 0 or channel > 1 then return false end
    end
    return true
end
Appearance.IsColor = isColor

local function inRange(low, high, whole)
    return function(value)
        return type(value) == "number" and value == value and value >= low and value <= high
            and (not whole or value % 1 == 0)
    end
end

local function choiceOf(list)
    return function(value)
        for _, choice in ipairs(type(list) == "function" and list() or list) do
            if choice.value == value then return true end
        end
        return false
    end
end

-- Media and Skin fill in their choice lists when they load.
Appearance.choices = {}
local function listed(key)
    return function(value) return choiceOf(Appearance.choices[key] or {})(value) end
end

-- Fonts and textures may come from another addon through LibSharedMedia and
-- register after login, so any name is kept; Media falls back while it is
-- missing. Choosing one in the window still requires it to be listed.
local function anyName(value) return type(value) == "string" and value ~= "" and #value <= 100 end

-- order: the keys in the order the settings pages show them.
Appearance.order = {
    "palette", "accent", "accentColor", "borderColor",
    "font", "numberFont", "outline", "shadow", "contrast",
    "texture", "barBackground", "iconZoom", "cooldownSwipe", "opacity",
    "theme", "hornFrames", "hornPlayer", "hornTarget", "hornFocus",
    "hornNormal", "hornElite", "hornRare", "hornRareElite", "hornBoss", "badgeNameplates", "badgeUnitFrames",
    "portraitBorders", "slotArt", "settingsBull", "ironEdges",
}
Appearance.defaults = {
    palette = "aurochs", accent = "gold", accentColor = { 1, 0.82, 0 }, borderColor = { 0, 0, 0 },
    font = "Friz Quadrata", numberFont = "Arial Narrow", outline = "auto", shadow = "auto", contrast = "off",
    texture = "Auro Bevel", barBackground = "flat", iconZoom = 8, cooldownSwipe = 80, opacity = 1,
    theme = "aurochs", hornFrames = "auto", hornPlayer = false, hornTarget = true, hornFocus = true,
    hornNormal = false, hornElite = true, hornRare = true, hornRareElite = true, hornBoss = true,
    badgeNameplates = true, badgeUnitFrames = true, portraitBorders = true, slotArt = true, settingsBull = true, ironEdges = true,
}
Appearance.MIN_OPACITY = 0.35
local validators = {
    palette = listed("palette"), accent = listed("accent"),
    accentColor = isColor, borderColor = isColor,
    font = anyName, numberFont = anyName, texture = anyName,
    outline = listed("outline"), shadow = listed("shadow"), contrast = listed("contrast"),
    barBackground = listed("barBackground"),
    iconZoom = inRange(0, 20, true), cooldownSwipe = inRange(0, 100, true),
    opacity = inRange(Appearance.MIN_OPACITY, 1),
    theme = listed("theme"), hornFrames = listed("hornFrames"),
}
for _, key in ipairs({ "hornPlayer", "hornTarget", "hornFocus", "hornNormal", "hornElite", "hornRare",
    "hornRareElite", "hornBoss", "badgeNameplates", "badgeUnitFrames", "portraitBorders", "slotArt", "settingsBull", "ironEdges" }) do
    validators[key] = function(value) return type(value) == "boolean" end
end

function Appearance:IsValid(key, value)
    local check = validators[key]
    return check ~= nil and check(value) == true
end

-- A value the player may choose now: valid, and for fonts and textures one
-- that is listed (registered) at this moment.
function Appearance:IsChoice(key, value)
    if not self:IsValid(key, value) then return false end
    if key == "font" or key == "numberFont" or key == "texture" then
        return choiceOf(self.choices[key] or {})(value)
    end
    return true
end

local function copy(value)
    if type(value) ~= "table" then return value end
    return { value[1], value[2], value[3] }
end

local function suite()
    return engine.settings and engine.settings.appearance
end

local function moduleStore(owner, create)
    local profile = engine.settings
    if not (profile and type(owner) == "string") then return end
    if type(profile.moduleAppearance) ~= "table" then
        if not create then return end
        profile.moduleAppearance = {}
    end
    local saved = profile.moduleAppearance[owner]
    if type(saved) ~= "table" then
        if not create then return end
        saved = { custom = false }
        profile.moduleAppearance[owner] = saved
    end
    return saved
end

function Appearance:IsCustom(owner)
    local saved = moduleStore(owner)
    return saved ~= nil and saved.custom == true
end

-- The value in effect for owner (a module name, or nil for the suite). Invalid
-- saved values are shown as the default without being overwritten.
function Appearance:Get(owner, key)
    assert(validators[key], "AuroEngine: unknown appearance key " .. tostring(key) .. ".")
    local saved = owner and moduleStore(owner)
    if saved and saved.custom == true and self:IsValid(key, saved[key]) then return copy(saved[key]) end
    local values = suite()
    local value = values and values[key]
    if self:IsValid(key, value) then return copy(value) end
    return copy(self.defaults[key])
end

-- The saved suite value is invalid (not just missing): for the one-time warning.
function Appearance:InvalidSuiteKeys()
    local values, invalid = suite(), {}
    if not values then return invalid end
    for _, key in ipairs(self.order) do
        if values[key] ~= nil and not self:IsValid(key, values[key]) then invalid[#invalid + 1] = key end
    end
    return invalid
end

local function refresh(owner)
    engine.Skin:Apply()
    engine:Fire("AppearanceChanged", owner)
end
Appearance.Refresh = function(_, owner) refresh(owner) end

-- Sets a suite value (owner nil) or a module's custom value. Fonts and
-- textures must be listed; everything is checked before it is saved.
-- Each theme's own look, picked with it: switching the suite's theme moves
-- these keys to the new theme's value, unless the player chose another.
Appearance.themeStyles = {
    aurochs = { palette = "aurochs", accent = "gold", texture = "Auro Bevel" },
    -- Flat is AuroUI's look before the Aurochs art, kept for players who prefer it.
    flat = { palette = "charcoal", accent = "amber", texture = "Auro Smooth" },
}

function Appearance:Set(owner, key, value)
    if not engine.settings then return nil, "Settings are not initialized." end
    if not validators[key] then return nil, "Unknown appearance setting " .. tostring(key) .. "." end
    if not self:IsChoice(key, value) then return nil, "Invalid appearance value for " .. key .. "." end
    if key == "theme" and owner == nil then
        local from, to = self.themeStyles[self:Get(nil, "theme")], self.themeStyles[value]
        if from and to and from ~= to then
            for styleKey, old in pairs(from) do
                if to[styleKey] ~= nil and self:Get(nil, styleKey) == old then suite()[styleKey] = copy(to[styleKey]) end
            end
        end
    end
    if owner then
        local saved = moduleStore(owner, true)
        saved[key] = copy(value)
    else
        suite()[key] = copy(value)
    end
    refresh(owner)
    return true
end

-- Turns a module's custom appearance on or off. The first time it turns on,
-- it starts from the suite values in effect; turning it off keeps the custom
-- values for later.
function Appearance:SetCustom(owner, custom)
    assert(type(owner) == "string" and type(custom) == "boolean", "AuroEngine: SetCustom(module, boolean).")
    if not engine.settings then return nil, "Settings are not initialized." end
    local saved = moduleStore(owner, true)
    if custom and not saved.initialized then
        for _, key in ipairs(self.order) do
            if saved[key] == nil then saved[key] = self:Get(nil, key) end
        end
        saved.initialized = true
    end
    saved.custom = custom
    refresh(owner)
    return true
end

-- Erases a module's custom appearance; it follows the suite again.
function Appearance:ResetCustom(owner)
    if not engine.settings then return nil, "Settings are not initialized." end
    local all = engine.settings.moduleAppearance
    if type(all) == "table" then all[owner] = nil end
    refresh(owner)
    return true
end

function Appearance:HasCustom(owner)
    local saved = moduleStore(owner)
    return saved ~= nil and (saved.custom == true or saved.initialized == true)
end

-- Returns every suite value to its default.
function Appearance:ResetSuite()
    local values = suite()
    if not values then return nil, "Settings are not initialized." end
    for key in pairs(values) do values[key] = nil end
    for _, key in ipairs({ "palette", "accent", "opacity" }) do values[key] = self.defaults[key] end
    refresh(nil)
    return true
end

-- The theme and AuroUI's look back to the brand defaults: Aurochs, every
-- theme switch, and the palette, accent and bar texture. Other choices stay.
Appearance.THEME_RESET_KEYS = { "theme", "hornFrames", "hornPlayer", "hornTarget", "hornFocus", "hornNormal",
    "hornElite", "hornRare", "hornRareElite", "hornBoss", "badgeNameplates", "badgeUnitFrames", "portraitBorders",
    "slotArt", "settingsBull", "ironEdges", "palette", "accent", "texture" }
function Appearance:ResetTheme()
    local values = suite()
    if not values then return nil, "Settings are not initialized." end
    for _, key in ipairs(self.THEME_RESET_KEYS) do values[key] = copy(self.defaults[key]) end
    refresh(nil)
    return true
end

-- Ownership --------------------------------------------------------------------

local owners = setmetatable({}, { __mode = "k" })

local function parentOf(region)
    if type(region) ~= "table" or type(region.GetParent) ~= "function" then return end
    if region.IsForbidden and region:IsForbidden() then return end
    local ok, parent = pcall(region.GetParent, region)
    if ok and type(parent) == "table" then return parent end
end

-- Marks region (and everything inside it) as drawn by module.
function Appearance:SetOwner(region, module)
    assert(type(region) == "table" and type(module) == "string", "AuroEngine: SetOwner(region, module).")
    owners[region] = module
    if self:IsCustom(module) then refresh(module) end
end

function Appearance:GetOwner(region)
    local depth = 0
    while region and depth < 64 do
        local owner = owners[region]
        if owner then return owner end
        region = parentOf(region)
        depth = depth + 1
    end
end

-- True when any module uses a custom appearance (most players: none), so the
-- common case never walks region parents.
function Appearance:AnyCustom()
    local all = engine.settings and engine.settings.moduleAppearance
    if type(all) ~= "table" then return false end
    for _, saved in pairs(all) do
        if type(saved) == "table" and saved.custom == true then return true end
    end
    return false
end

-- The owner whose custom look applies to region, or nil for the suite.
function Appearance:CustomOwner(region)
    if not self:AnyCustom() then return end
    local owner = self:GetOwner(region)
    if owner and self:IsCustom(owner) then return owner end
end

-- handle:SetAppearanceOwner(region): region (and its children) is drawn by
-- this module, so it follows the module's custom appearance when it has one.
function engine.ModuleHandle:SetAppearanceOwner(region)
    Appearance:SetOwner(region, self.name)
    return region
end

-- The Appearance page (the suite look) and the Appearance section a module
-- page gets with RegisterModule `appearance = true` (Use suite appearance, or
-- Custom for this module). One builder makes both, so they always match.
local _, engine = ...
local Appearance, Media = engine.Appearance, engine.Media

local function percent(value) return math.floor(value * 100 + 0.5) .. "%" end
local function whole(value) return value .. "%" end

local SPECS = {
    palette = { type = "select", label = "Palette",
        description = "The color family of AuroUI's windows, panels and frames. Every palette keeps white text readable." },
    accent = { type = "select", label = "Accent",
        description = "Highlights such as selected items and mover outlines. Class color follows this character; "
            .. "Custom color uses the color below." },
    accentColor = { type = "color", label = "Custom accent color",
        description = "The accent when Accent is Custom color." },
    borderColor = { type = "color", label = "Border color",
        description = "The 1-pixel border around AuroUI windows, panels, frames and controls. Black by default." },
    font = { type = "select", label = "Font",
        description = "The typeface of AuroUI's text. Inter is the default; the Blizzard fonts and fonts other addons "
            .. "share through LibSharedMedia are listed too." },
    numberFont = { type = "select", label = "Number font",
        description = "Font for numbers: cooldowns, durations, stack counts, health and power values. Condensed fonts "
            .. "such as Barlow Condensed fit more digits on small icons." },
    outline = { type = "select", label = "Text outline",
        description = "Outline for AuroUI text. Module default keeps each module's own choice (unit names outlined, "
            .. "menu text plain)." },
    shadow = { type = "select", label = "Text shadow",
        description = "A 1-pixel drop shadow behind AuroUI text. By default it is drawn only when the text has no outline." },
    contrast = { type = "select", label = "Bar text contrast",
        description = "Adaptive black/white text picks readable text for the bar's fill color; warning colors are kept. "
            .. "Adaptive background adds a dark strip behind text on unit and group frames. Off keeps the classic look." },
    texture = { type = "select", label = "Bar texture",
        description = "The texture of health, power, cast and meter bars. Auro Smooth is the default; Gloss, Bevel and "
            .. "Silk add shading. Textures other addons share through LibSharedMedia are listed too." },
    barBackground = { type = "select", label = "Bar background",
        description = "What fills the empty part of a bar, such as missing health: a flat color (the classic look), or "
            .. "the bar texture darkened, so shaded textures run the full width." },
    iconZoom = { type = "range", label = "Icon zoom", min = 0, max = 20, step = 1, format = whole,
        description = "Percent cropped from each edge of action, aura and bag icons. 8% hides Blizzard's grey icon "
            .. "border; 0 shows the whole icon." },
    cooldownSwipe = { type = "range", label = "Cooldown sweep darkness", min = 0, max = 100, step = 5, format = whole,
        description = "Opacity of the dark sweep over icons on cooldown. 0 hides it; countdown numbers are unchanged." },
    opacity = { type = "range", label = "Surface opacity", min = Appearance.MIN_OPACITY, max = 1, step = 0.05,
        format = percent,
        description = "How opaque AuroUI backgrounds are. Text and gameplay colors are unchanged; the settings window "
            .. "stays opaque." },
}

local SECTIONS = {
    { label = "Colors", keys = { "palette", "accent", "accentColor", "borderColor" } },
    { label = "Text", keys = { "font", "numberFont", "outline", "shadow", "contrast" } },
    { label = "Bars and icons", keys = { "texture", "barBackground", "iconZoom", "cooldownSwipe" } },
    { label = "Surfaces", keys = { "opacity" } },
}

local function choicesFor(key)
    local source = Appearance.choices[key]
    local list = type(source) == "function" and source() or source or {}
    local result = {}
    for i, choice in ipairs(list) do
        local label = choice.label
        if key ~= "font" and key ~= "numberFont" and key ~= "texture" and choice.value == Appearance.defaults[key]
            and not label:find("(default)", 1, true) then
            label = label .. " (default)"
        end
        result[i] = { value = choice.value, label = label }
    end
    return result
end

-- One setting row for key. owner is nil for the suite page, or a module name;
-- locked(owner) says the row only shows values (the module follows the suite).
local function control(owner, key, locked)
    local spec = SPECS[key]
    local setting = {
        type = spec.type, label = spec.label, description = spec.description,
        min = spec.min, max = spec.max, step = spec.step, format = spec.format,
        get = function() return Appearance:Get(owner, key) end,
        set = function(value)
            local ok, problem = Appearance:Set(owner, key, value)
            if not ok then print("AuroUI: " .. problem) end
        end,
    }
    if spec.type == "select" then setting.choices = function() return choicesFor(key) end end
    local function customAccentOff() return Appearance:Get(owner, "accent") ~= "custom" end
    if locked or key == "accentColor" then
        setting.disabled = function()
            if locked and locked() then return true end
            return key == "accentColor" and customAccentOff()
        end
        setting.disabledReason = function()
            if locked and locked() then return "this module follows the suite appearance" end
            return "set Accent to Custom color to use it"
        end
    end
    return setting
end

function engine:BuildAppearanceSettings()
    local settings = {}
    for _, section in ipairs(SECTIONS) do
        settings[#settings + 1] = { type = "header", label = section.label }
        for _, key in ipairs(section.keys) do
            settings[#settings + 1] = control(nil, key)
            if key == "contrast" then
                settings[#settings + 1] = { type = "button", label = "Retry fonts",
                    description = "Load AuroUI's fonts again after the game fell back to its own font on a cold start.",
                    disabled = function() return Media:CountFallbacks() == 0 end,
                    disabledReason = "every font loaded",
                    action = function() Media:RetryFonts() end }
            end
        end
    end
    for _, setting in ipairs(self:BuildLauncherSettings()) do settings[#settings + 1] = setting end
    settings[#settings + 1] = { type = "header", label = "Reset" }
    settings[#settings + 1] = { type = "button", label = "Reset appearance", confirm = true,
        description = "Return every choice on this page to its default. Modules with a custom appearance keep theirs.",
        action = function() Appearance:ResetSuite() end }
    return settings
end

-- The Appearance section appended to a module's page.
function engine:BuildModuleAppearanceSettings(name)
    local function following() return not Appearance:IsCustom(name) end
    local settings = {
        { type = "header", label = "Appearance" },
        { type = "select", label = "Appearance source",
          description = "Use suite appearance follows the Appearance page, so a change there restyles " .. name
              .. " too. Custom for this module gives it its own look; switching back keeps the custom choices for later.",
          choices = { { value = "suite", label = "Use suite appearance (default)" },
              { value = "custom", label = "Custom for this module" } },
          get = function() return Appearance:IsCustom(name) and "custom" or "suite" end,
          set = function(value) Appearance:SetCustom(name, value == "custom") end },
    }
    for _, section in ipairs(SECTIONS) do
        for _, key in ipairs(section.keys) do settings[#settings + 1] = control(name, key, following) end
    end
    settings[#settings + 1] = { type = "button", label = "Reset custom appearance", confirm = true,
        description = "Erase " .. name .. "'s custom choices and follow the suite appearance again. Positions and "
            .. "behavior are unchanged.",
        disabled = function() return not Appearance:HasCustom(name) end,
        disabledReason = "this module has no custom appearance",
        action = function() Appearance:ResetCustom(name) end }
    return settings
end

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
        description = "The typeface of AuroUI's text. Blizzard's Friz Quadrata is the default; Inter, the other "
            .. "bundled fonts and fonts other addons share through LibSharedMedia are listed too." },
    numberFont = { type = "select", label = "Number font",
        description = "Font for numbers: cooldowns, durations, stack counts, health and power values. Blizzard's "
            .. "Arial Narrow is the default; narrow fonts fit more digits on small icons." },
    outline = { type = "select", label = "Text outline",
        description = "Outline for AuroUI text. Module default keeps each module's own choice (unit names outlined, "
            .. "menu text plain)." },
    shadow = { type = "select", label = "Text shadow",
        description = "A 1-pixel drop shadow behind AuroUI text. By default it is drawn only when the text has no outline." },
    contrast = { type = "select", label = "Bar text contrast",
        description = "Adaptive black/white text picks readable text for the bar's fill color; warning colors are kept. "
            .. "Adaptive background adds a dark strip behind text on unit and group frames. Off keeps the classic look." },
    texture = { type = "select", label = "Bar texture",
        description = "The texture of health, power, cast and meter bars. Auro Bevel (shaded, to sit with the Aurochs "
            .. "art) is the default; Flat brings Auro Smooth. Textures other addons share through LibSharedMedia are listed too." },
    barBackground = { type = "select", label = "Bar background",
        description = "What fills the empty part of a bar, such as missing health: a flat color (the classic look), or "
            .. "the bar texture darkened, so shaded textures run the full width." },
    iconZoom = { type = "range", label = "Icon zoom", min = 0, max = 20, step = 1, format = whole,
        description = "Percent cropped from each edge of action, aura and bag icons. 8% hides Blizzard's grey icon "
            .. "border; 0 shows the whole icon." },
    cooldownSwipe = { type = "range", label = "Cooldown sweep darkness", min = 0, max = 100, step = 5, format = whole,
        description = "Opacity of the dark sweep over icons on cooldown. 0 hides it; countdown numbers are unchanged." },
    theme = { type = "select", label = "Theme",
        description = "Aurochs (the default) adds AuroUI's bull art: horn frames where Blizzard shows its elite "
            .. "dragon, bull badges, iron rims and the shaded bar. Flat is AuroUI's earlier plain look: charcoal, amber, "
            .. "the smooth bar and no art on frames. The bull icon and the settings bull show in both." },
    hornFrames = { type = "select", label = "Horn frames",
        description = "The horn frames' metal in the Aurochs theme. Match the unit draws iron, and gold, silver, "
            .. "gold and silver or ember for elites, rares, rare elites and bosses, as the badges. A metal draws "
            .. "that one everywhere. Off: no horn frames." },
    hornPlayer = { type = "toggle", label = "Horns on the player frame",
        description = "Off by default, so the horns mark only targets worth noticing." },
    hornTarget = { type = "toggle", label = "Horns on the target frame",
        description = "For the unit kinds ticked below." },
    hornFocus = { type = "toggle", label = "Horns on the focus frame",
        description = "For the unit kinds ticked below." },
    hornNormal = { type = "toggle", label = "Horns for ordinary units",
        description = "Players and ordinary mobs on the target and focus frames. Off by default." },
    hornElite = { type = "toggle", label = "Horns for elites", description = "Gold when matching the unit." },
    hornRare = { type = "toggle", label = "Horns for rares", description = "Silver when matching the unit." },
    hornRareElite = { type = "toggle", label = "Horns for rare elites",
        description = "Gold and silver when matching the unit." },
    hornBoss = { type = "toggle", label = "Horns for bosses",
        description = "World and raid bosses (??), ember when matching the unit." },
    badgeNameplates = { type = "toggle", label = "Bull heads on nameplates",
        description = "Elite, rare and boss nameplates get a bull's head on the bar's left end in place of + and R." },
    badgeUnitFrames = { type = "toggle", label = "Badges on unit frames",
        description = "Unit frames without horns show a bull badge after the level in place of +, R, R+ and B. "
            .. "Horns already say elite, rare or boss." },
    ironEdges = { type = "toggle", label = "Iron edges",
        description = "A crisp iron rim round every AuroUI unit frame without horns, and a finer one round "
            .. "nameplates (which grow 2 pixels taller), windows, menus and the raid tools, so plain surfaces "
            .. "match the art." },
    settingsBull = { type = "toggle", label = "Bull behind the settings",
        description = "A faint charging bull behind every page of this window, in either theme." },
    slotArt = { type = "toggle", label = "Bull on empty slots",
        description = "A faint dark bull behind empty action buttons and bag slots; a spell or an item covers it." },
    portraitBorders = { type = "toggle", label = "Portrait borders",
        description = "A thin border round unit frame portraits in the unit's metal: iron for ordinary units, gold, "
            .. "silver or ember for elites, rares and bosses. Not where horns already frame it." },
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
-- Suite-wide only: modules have no theme of their own.
local THEME = { label = "Theme", keys = { "theme", "hornFrames", "hornPlayer", "hornTarget", "hornFocus",
    "hornNormal", "hornElite", "hornRare", "hornRareElite", "hornBoss", "badgeNameplates", "badgeUnitFrames",
    "portraitBorders", "slotArt", "settingsBull", "ironEdges" } }
local THEME_KEYS = {}
-- Brand pieces that show in every theme: their switches work in Flat too.
local BRAND_KEYS = { settingsBull = true }
for i = 2, #THEME.keys do THEME_KEYS[THEME.keys[i]] = true end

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
-- hiddenWhen() hides the row (the module follows the suite: its rows would
-- only repeat the Appearance page, greyed out).
local function control(owner, key, hiddenWhen)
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
    if hiddenWhen then setting.hidden = hiddenWhen end
    if THEME_KEYS[key] and not BRAND_KEYS[key] then
        setting.disabled = function() return Appearance:Get(nil, "theme") ~= "aurochs" end
        setting.disabledReason = "set Theme to Aurochs to use it"
    end
    if key == "accentColor" then
        setting.disabled = customAccentOff
        setting.disabledReason = "set Accent to Custom color to use it"
    end
    return setting
end

-- Blizzard's UI scale (ENG-91). AuroUI sizes are UI units, so this one scale
-- resizes Blizzard's interface and AuroUI together, and both keep their
-- proportions on any screen without a resolution factor, so
-- AuroUI has no scale of its own.
-- Blizzard's options allow 64% to 100%; changes wait for combat to end.
local SCALE_MIN, SCALE_MAX = 64, 100

local function cvarsAvailable() return type(GetCVar) == "function" and type(SetCVar) == "function" end
local function scaleOn() return cvarsAvailable() and tonumber(GetCVar("useUiScale")) == 1 end
local function scalePercent()
    local value = cvarsAvailable() and tonumber(GetCVar("uiScale"))
    return value and math.floor(value * 100 + 0.5) or nil
end
local function inCombat() return type(InCombatLockdown) == "function" and InCombatLockdown() and true or false end

local function stepUnavailable(direction)
    if inCombat() then return "change the scale after combat" end
    if not scaleOn() then return "turn on Use Blizzard UI scale first" end
    local value = scalePercent()
    if not value then return "the client does not report its scale" end
    if direction < 0 and value <= SCALE_MIN then return "the scale is at Blizzard's smallest, " .. SCALE_MIN .. "%" end
    if direction > 0 and value >= SCALE_MAX then return "the scale is at Blizzard's largest, " .. SCALE_MAX .. "%" end
end

local function stepScale(direction)
    if stepUnavailable(direction) then return end
    local value = math.max(SCALE_MIN, math.min(SCALE_MAX, scalePercent() + direction))
    SetCVar("uiScale", string.format("%.2f", value / 100))
end

local function scaleStep(direction)
    return { type = "button", label = direction < 0 and "Smaller (-1%)" or "Larger (+1%)",
        description = "Make Blizzard's interface and AuroUI one percent "
            .. (direction < 0 and "smaller" or "larger") .. ", between " .. SCALE_MIN .. "% and " .. SCALE_MAX .. "%.",
        hidden = function() return not cvarsAvailable() end,
        disabled = function() return stepUnavailable(direction) ~= nil end,
        disabledReason = function() return stepUnavailable(direction) end,
        action = function() stepScale(direction) end }
end

function engine:BuildScaleSettings()
    return {
        { type = "header", label = "Scale" },
        { type = "note", label = "Scale note", text = function()
            local value = scaleOn() and scalePercent()
            return "AuroUI follows Blizzard's UI scale, so one scale sizes the whole interface and it keeps its "
                .. "proportions on any screen. " .. (value and ("Blizzard UI scale: " .. value .. "%.")
                    or "Blizzard UI scale is off: the game picks the scale for your screen.")
        end },
        { type = "toggle", label = "Use Blizzard UI scale",
          description = "Blizzard's own setting (Options > Graphics). Off, the game picks the scale for your screen.",
          hidden = function() return not cvarsAvailable() end,
          disabled = inCombat, disabledReason = "change the scale after combat",
          get = scaleOn,
          set = function(value) if not inCombat() then SetCVar("useUiScale", value and "1" or "0") end end },
        scaleStep(-1),
        scaleStep(1),
    }
end

function engine:BuildAppearanceSettings()
    local settings = {}
    local sections = { THEME }
    for _, section in ipairs(SECTIONS) do sections[#sections + 1] = section end
    for _, section in ipairs(sections) do
        settings[#settings + 1] = { type = "header", label = section.label }
        for _, key in ipairs(section.keys) do
            settings[#settings + 1] = control(nil, key)
            if key == "ironEdges" then
                settings[#settings + 1] = { type = "button", label = "Reset theme to defaults", confirm = true,
                    description = "Back to AuroUI's own look: the Aurochs theme with every switch above at its "
                        .. "default, the Aurochs palette, Blizzard's gold and the shaded bar. Other choices stay.",
                    action = function() Appearance:ResetTheme() end }
            end
            if key == "contrast" then
                settings[#settings + 1] = { type = "button", label = "Retry fonts",
                    description = "Load AuroUI's fonts again after the game fell back to its own font on a cold start.",
                    disabled = function() return Media:CountFallbacks() == 0 end,
                    disabledReason = "every font loaded",
                    action = function() Media:RetryFonts() end }
            end
        end
    end
    for _, setting in ipairs(self:BuildScaleSettings()) do settings[#settings + 1] = setting end
    if self.BuildBlizzardFontSettings then
        for _, setting in ipairs(self:BuildBlizzardFontSettings()) do settings[#settings + 1] = setting end
    end
    if self.BuildReadabilitySettings then
        for _, setting in ipairs(self:BuildReadabilitySettings()) do settings[#settings + 1] = setting end
    end
    for _, setting in ipairs(self:BuildLauncherSettings()) do settings[#settings + 1] = setting end
    settings[#settings + 1] = { type = "header", label = "Reset" }
    settings[#settings + 1] = { type = "button", label = "Reset appearance", confirm = true,
        description = "Return every choice on this page to its default. Modules with a custom appearance keep theirs.",
        action = function() Appearance:ResetSuite() end }
    return settings
end

-- The Appearance section appended to a module's page.
-- While the module follows the suite, the section is the choice and a way to
-- the Appearance page; its own rows show only for a custom look.
function engine:BuildModuleAppearanceSettings(name)
    local function following() return not Appearance:IsCustom(name) end
    local title = self:ModuleTitle(name)
    local settings = {
        { type = "header", label = "Appearance" },
        { type = "select", label = "Appearance source",
          description = "Use suite appearance follows the Appearance page, so a change there restyles " .. title
              .. " too. Custom for this module gives it its own look; switching back keeps the custom choices for later.",
          choices = { { value = "suite", label = "Use suite appearance (default)" },
              { value = "custom", label = "Custom for this module" } },
          get = function() return Appearance:IsCustom(name) and "custom" or "suite" end,
          set = function(value) Appearance:SetCustom(name, value == "custom") end },
        { type = "button", label = "Open the Appearance page", hidden = function() return not following() end,
          description = "Colors, fonts, bar textures and icons for every module that follows the suite.",
          action = function() engine:SelectOptionsPage("Appearance") end },
    }
    for _, section in ipairs(SECTIONS) do
        for _, key in ipairs(section.keys) do settings[#settings + 1] = control(name, key, following) end
    end
    settings[#settings + 1] = { type = "button", label = "Reset custom appearance", confirm = true,
        description = "Erase " .. title .. "'s custom choices and follow the suite appearance again. Positions and "
            .. "behavior are unchanged.",
        hidden = function() return not Appearance:HasCustom(name) end,
        action = function() Appearance:ResetCustom(name) end }
    return settings
end

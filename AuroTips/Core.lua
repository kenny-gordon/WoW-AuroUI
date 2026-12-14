-- AuroTips: settings, fonts, repair and module registration (/auro tips).
-- Skin.lua styles the tooltips, Info.lua and Inspect.lua add content,
-- Health.lua styles the health bar and Anchor.lua places GameTooltip. Every setting applies live, in combat too:
-- tooltips are not protected frames.
local addonName, tips = ...
local engine = AuroEngine
local unpack = unpack or table.unpack
local UnitFrame = engine.UnitFrame
local db, handle

local LIMITS = { textSize = { 8, 20 }, titleSize = { 8, 24 }, smallSize = { 6, 18 }, healthBarHeight = { 4, 24 } }
local SCALE = { 0.5, 1.5 }

local defaults = {
    addonTooltips = true, opaque = false, scale = 1,
    -- Blizzard's font by default, as AuroUI's unit frames (question 1);
    -- Blizzard's sizes.
    textStyle = "blizzard", textSize = 12, titleSize = 14, smallSize = 10,
    -- Units.
    unitBorder = true, classNames = true, showTarget = true, targetedBy = true,
    showGuildRank = true, showItemLevel = true,
    -- Items and spells; ID lines off (question 4).
    itemBorder = true, showItemItemLevel = true, showIDs = false,
    -- The health bar.
    showHealthBar = true, healthBarColor = "unit", healthFormat = "none", numberStyle = "short",
    healthBarHeight = 12,
    -- Placement and combat.
    anchor = "default", cursorDirection = "automatic", cursorDistance = 24,
    anchorPosition = { point = "BOTTOMRIGHT", x = -100, y = 110 },
    combatHide = "never", combatModifier = "shift",
}
tips.defaults = defaults

local BAR_COLORS = {
    { value = "unit", label = "Class or reaction" },
    { value = "blizzard", label = "Blizzard's green" },
}
-- The unit frames' value formats, without Custom.
local HEALTH_FORMATS = {}
for _, choice in ipairs(UnitFrame.formats) do
    if choice.value ~= "custom" then HEALTH_FORMATS[#HEALTH_FORMATS + 1] = choice end
end
local CHOICES = { textStyle = UnitFrame.textStyles, healthBarColor = BAR_COLORS, healthFormat = HEALTH_FORMATS,
    numberStyle = UnitFrame.numberStyles, anchor = tips.anchors, cursorDirection = tips.cursorDirections,
    combatHide = tips.combatModes, combatModifier = tips.modifiers }
LIMITS.cursorDistance = tips.CURSOR_DISTANCE

-- Fonts ----------------------------------------------------------------------------------------
-- The three font objects every tooltip line uses. Blizzard's own font,
-- outline and shadow are recorded first, so they come back live.

local FONTS = { { "GameTooltipText", "textSize" }, { "GameTooltipHeaderText", "titleSize" },
    { "GameTooltipTextSmall", "smallSize" } }
local nativeFonts = {}

local function fontObject(name)
    local object = _G[name]
    if type(object) == "table" and object.SetFont and object.GetFont then return object end
end

local function remember(name, object)
    if nativeFonts[name] then return end
    local path, size, flags = object:GetFont()
    local native = { path = path, size = size, flags = flags or "" }
    if object.GetShadowOffset then native.shadowX, native.shadowY = object:GetShadowOffset() end
    if object.GetShadowColor then native.shadow = { object:GetShadowColor() } end
    nativeFonts[name] = native
end

local function restoreFonts()
    for _, entry in ipairs(FONTS) do
        local name = entry[1]
        local object, native = fontObject(name), nativeFonts[name]
        if object and native then
            engine.Media:Untrack(object)
            if native.path then object:SetFont(native.path, native.size, native.flags) end
            if native.shadowX and object.SetShadowOffset then object:SetShadowOffset(native.shadowX, native.shadowY) end
            if native.shadow and object.SetShadowColor then object:SetShadowColor(unpack(native.shadow)) end
        end
    end
end

-- Blizzard's font keeps Blizzard's face, outline and shadow and only takes
-- the size; the other styles are AuroUI's text styles.
local function applyFonts()
    if not tips.active then return restoreFonts() end
    for _, entry in ipairs(FONTS) do
        local name, key = entry[1], entry[2]
        local object = fontObject(name)
        if object then
            remember(name, object)
            local native = nativeFonts[name]
            if db.textStyle == "blizzard" then
                engine.Media:Untrack(object)
                if native.path then object:SetFont(native.path, db[key], native.flags) end
                if native.shadowX and object.SetShadowOffset then object:SetShadowOffset(native.shadowX, native.shadowY) end
                if native.shadow and object.SetShadowColor then object:SetShadowColor(unpack(native.shadow)) end
            else
                UnitFrame:SetTextStyle(object, db[key], db.textStyle)
            end
        end
    end
end

-- Applying -------------------------------------------------------------------------------------

-- shown: the module is on (onEnable and onDisable pass it; the handle still
-- reads as on while it turns off).
function tips:Apply(shown)
    if not db then return end
    if shown == nil then shown = handle:IsEnabled() end
    self.active = shown and true or false
    if self.active then
        self:InstallStyleHooks()
        self:InstallInfoHooks()
        self:InstallAnchorHooks()
        self:SkinAll()
        if not db.classNames then self:RestoreAllNameColors() end
    else
        self:UnskinAll()
    end
    applyFonts()
    self:ApplyHealth()
    self:ApplyAnchor()
end

local function refresh() tips:Apply() end

-- A damaged saved value goes back to its default and is logged.
local function repair(saved)
    local fixed = {}
    for key, range in pairs(LIMITS) do
        local value = saved[key]
        if type(value) ~= "number" or value % 1 ~= 0 or value < range[1] or value > range[2] then
            saved[key] = defaults[key]
            fixed[#fixed + 1] = key
        end
    end
    if type(saved.scale) ~= "number" or saved.scale < SCALE[1] or saved.scale > SCALE[2] then
        saved.scale = defaults.scale
        fixed[#fixed + 1] = "scale"
    end
    if not engine.Layout:IsValidPosition(saved.anchorPosition) then
        saved.anchorPosition = { point = tips.anchorPosition.point, x = tips.anchorPosition.x,
            y = tips.anchorPosition.y }
        fixed[#fixed + 1] = "anchorPosition"
    end
    for key, choices in pairs(CHOICES) do
        local valid = false
        for _, choice in ipairs(choices) do valid = valid or choice.value == saved[key] end
        if not valid then
            saved[key] = defaults[key]
            fixed[#fixed + 1] = key
        end
    end
    for key, value in pairs(defaults) do
        if type(value) == "boolean" and type(saved[key]) ~= "boolean" then
            saved[key] = value
            fixed[#fixed + 1] = key
        end
    end
    if #fixed > 0 then
        engine.Log:Warn(addonName, "settings.repair", "Restored defaults for damaged settings: "
            .. table.concat(fixed, ", ") .. ".")
    end
    return fixed
end
tips.Repair = function(_, saved) return repair(saved) end

-- Commands -------------------------------------------------------------------------------------

local function onCommand(rest)
    local command = rest:lower()
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
    elseif command == "ids" then
        if not tips.active then return print("AuroTips: turn AuroTips on first.") end
        local ok, failure = engine:SetOption(addonName, "showIDs", not db.showIDs)
        if handle:Report(ok, failure) then print("AuroTips: ID lines " .. (db.showIDs and "on." or "off.")) end
    elseif command == "scan" then
        if not tips.active then
            print("AuroTips: turn AuroTips on first.")
        else
            print("AuroTips: styled " .. tips:SkinAll() .. " tooltips.")
        end
    elseif command == "find" then
        print("AuroTips: hover the tooltip to check; the report follows in 3 seconds.")
        tips:FindTooltips(function(line) print("AuroTips: " .. line) end)
    else
        print("AuroTips: use /auro tips enable, disable, ids, scan or find.")
    end
end

-- Settings -------------------------------------------------------------------------------------

local function notCursor() return db.anchor ~= "cursor" and db.anchor ~= "cursorWorld" end
local function placedAtCursor() return notCursor() or db.cursorDirection == "automatic" end
local function setting(entry)
    entry.apply, entry.safe = refresh, true
    return entry
end

-- Sections follow Docs/Reviews/Menus-Review-2026-12.md: General, the tooltip's own parts, then Text,
-- Size and layout and Visibility.
local settings = {
    { type = "header", label = "General" },
    setting({ type = "toggle", key = "addonTooltips", label = "Style addon tooltips",
      description = "Other addons' tooltips that use Blizzard's tooltip style, and library tooltips." }),
    setting({ type = "toggle", key = "opaque", label = "Keep tooltips opaque",
      description = "A solid background whatever the surface opacity under Appearance." }),
    { type = "header", label = "Units" },
    setting({ type = "toggle", key = "unitBorder", label = "Class and reaction borders",
      description = "Players' borders take their class color; everything else its reaction." }),
    setting({ type = "toggle", key = "classNames", label = "Class-colored names",
      description = "Players' names in their class color. Blizzard's text stays as it is." }),
    setting({ type = "toggle", key = "showTarget", label = "Target line",
      description = "Who the unit targets; YOU when it is you." }),
    setting({ type = "toggle", key = "targetedBy", label = "Targeted by",
      description = "Group members targeting the unit, in class colors. Out of combat only: the client hides "
          .. "who targets what in combat." }),
    setting({ type = "toggle", key = "showGuildRank", label = "Guild rank",
      description = "Players' guild rank after their guild name." }),
    setting({ type = "toggle", key = "showItemLevel", label = "Item level",
      description = "Players' average equipped item level. Other players need an inspect: only out of combat, "
          .. "at most every 1.5 seconds, and kept for ten minutes." }),
    { type = "header", label = "Health bar" },
    setting({ type = "toggle", key = "showHealthBar", label = "Show the health bar",
      description = "A health bar under unit tooltips." }),
    setting({ type = "select", key = "healthBarColor", label = "Bar color", choices = BAR_COLORS,
      description = "The health bar's color: class or reaction, or Blizzard's green." }),
    setting({ type = "select", key = "healthFormat", label = "Health text", choices = HEALTH_FORMATS,
      description = "Shows restricted health too, as the unit frames." }),
    setting({ type = "select", key = "numberStyle", label = "Numbers", choices = UnitFrame.numberStyles,
      description = "How the health text writes large numbers." }),
    setting({ type = "range", key = "healthBarHeight", label = "Bar height with text",
      min = LIMITS.healthBarHeight[1], max = LIMITS.healthBarHeight[2], step = 1, advanced = true,
      description = "The health bar's height while it shows health text." }),
    { type = "header", label = "Items and spells" },
    setting({ type = "toggle", key = "itemBorder", label = "Quality borders",
      description = "Items' borders take their quality color; common items stay neutral." }),
    setting({ type = "toggle", key = "showItemItemLevel", label = "Item level on gear",
      description = "Unless the client prints one already." }),
    setting({ type = "toggle", key = "showIDs", label = "ID lines",
      description = "Item, spell, aura and NPC IDs. /auro tips ids toggles them." }),
    { type = "header", label = "Text" },
    setting({ type = "select", key = "textStyle", label = "Text style", choices = UnitFrame.textStyles,
      description = "Blizzard's font keeps Blizzard's look. Follow Appearance uses the font, outline and shadow "
          .. "chosen under Appearance." }),
    setting({ type = "range", key = "textSize", label = "Text size", min = LIMITS.textSize[1],
      max = LIMITS.textSize[2], step = 1, description = "The size of the tooltip's body text." }),
    setting({ type = "range", key = "titleSize", label = "Title size", min = LIMITS.titleSize[1],
      max = LIMITS.titleSize[2], step = 1, advanced = true, description = "The first line: a name or an item." }),
    setting({ type = "range", key = "smallSize", label = "Small text size", min = LIMITS.smallSize[1],
      max = LIMITS.smallSize[2], step = 1, advanced = true,
      description = "The size of small lines, such as an item's sell price and requirements." }),
    { type = "header", label = "Size and layout" },
    setting({ type = "select", key = "anchor", label = "Tooltip position", choices = tips.anchors,
      description = "Where tooltips on Blizzard's default spot show. Tooltips other addons place stay theirs. "
          .. "Move the fixed position with /auro unlock." }),
    setting({ type = "select", key = "cursorDirection", label = "Side of the cursor", choices = tips.cursorDirections,
      description = "Which side of the cursor the tooltip opens on.",
      disabled = notCursor, disabledReason = "Choose a cursor position first." }),
    setting({ type = "range", key = "cursorDistance", label = "Distance from the cursor", min = tips.CURSOR_DISTANCE[1],
      max = tips.CURSOR_DISTANCE[2], step = 1, description = "The gap between the cursor and the tooltip.",
      disabled = placedAtCursor,
      disabledReason = "Choose a side of the cursor first." }),
    setting({ type = "range", key = "scale", label = "Tooltip scale", min = SCALE[1], max = SCALE[2], step = 0.05,
      format = function(value) return math.floor(value * 100 + 0.5) .. "%" end,
      description = "Blizzard's tooltips only; addons keep their own scale." }),
    { type = "header", label = "Visibility" },
    setting({ type = "select", key = "combatHide", label = "Hide in combat", choices = tips.combatModes,
      description = "World units are the ones under the cursor in the world, not on unit frames." }),
    setting({ type = "select", key = "combatModifier", label = "Show while holding", choices = tips.modifiers,
      description = "Holding this key shows tooltips that combat would hide.",
      disabled = function() return db.combatHide == "never" end,
      disabledReason = "Choose what hides in combat first." }),
}

handle = engine:RegisterModule(addonName, {
    title = "Tooltips",
    minApi = 3,
    version = 1,
    enabledByDefault = false,
    -- The page ends with Appearance: follow the suite or use a custom look.
    appearance = true,
    defaults = defaults,
    category = "Interface",
    command = "tips",
    description = "Tooltips: AuroUI's look on Blizzard's tooltips, borders, names, targets, item levels and IDs.",
    settings = settings,
    about = "AuroUI's flat look on Blizzard's tooltips. Blizzard's lines stay as they are. Turning this off "
        .. "gives Blizzard's tooltips back.",
    selfTest = function(add)
        local tooltip = rawget(_G, "GameTooltip")
        if not tooltip then return add("fail", "Blizzard's GameTooltip was not found.") end
        if tips:IsSkinned(tooltip) then add("pass", "GameTooltip is styled.")
        else add("fail", "GameTooltip is not styled.") end
    end,
    setup = function(saved)
        repair(saved)
        db = saved
        tips.db, tips.handle = saved, handle
        engine.Layout:Register(addonName, "anchor", {
            label = "Tooltips",
            -- Blizzard Classic and Modern: the bottom right corner of Blizzard's tooltip spot.
            default = {
                aurochs = tips.anchorPosition,
                classic = { point = "BOTTOMRIGHT", x = -9, y = 85 },
                modern = { point = "BOTTOMRIGHT", x = -9, y = 85 },
            },
            get = function() return db.anchorPosition end,
            size = function() return tips.ANCHOR_SIZE[1], tips.ANCHOR_SIZE[2] end,
            isActive = function() return handle:IsEnabled() and db.anchor == "screen" end,
            apply = function() tips:ApplyAnchor() end,
        })
    end,
    onEnable = function()
        -- Load-on-demand tooltips (ItemRef and others) appear later.
        handle:RegisterEvent("ADDON_LOADED", function() if tips.active then tips:SkinAll() end end)
        handle:RegisterEvent("INSPECT_READY", function(_, guid) if tips.active then tips:OnInspectReady(guid) end end)
        handle:RegisterEvent("UNIT_TARGET", function() if tips.active then tips:OnUnitTarget() end end)
        tips:Apply(true)
    end,
    onDisable = function() tips:Apply(false) end,
    onProfile = function(saved)
        repair(saved)
        db = saved
        tips.db = saved
        tips:Apply()
    end,
    onCommand = onCommand,
})

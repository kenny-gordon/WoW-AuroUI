-- AuroPlates: settings, repair, Blizzard's nameplate settings, commands and
-- module registration (/auro plates). Color.lua picks colors, Native.lua
-- handles Blizzard's plate, Plate.lua draws the overlay.
local addonName, plates = ...
local engine = AuroEngine
_G.AuroPlates = plates
plates.name = addonName
local db, handle

-- min, max, step.
local LIMITS = {
    width = { 40, 300, 1 }, height = { 4, 40, 1 }, nameFontSize = { 6, 24, 1 }, castHeight = { 8, 30, 1 },
    targetScale = { 1, 1.5, 0.05 }, nonTargetAlpha = { 0.2, 1, 0.05 }, executePercent = { 0, 50, 1 },
    friendlyScale = { 0.75, 1.5, 0.05 }, enemyScale = { 0.75, 1.5, 0.05 }, eliteScale = { 0.75, 1.5, 0.05 },
    bossScale = { 0.75, 1.5, 0.05 }, petScale = { 0.75, 1.5, 0.05 },
    auraDebuffs = { 0, 10, 1 }, auraBuffs = { 0, 6, 1 }, auraSize = { 10, 30, 1 },
}

local ROLES = { { value = "auto", label = "Automatic" }, { value = "tank", label = "Tank" },
    { value = "damage", label = "Damage or healer" } }
local NAME_COLORS = { { value = "white", label = "White" }, { value = "unit", label = "Class or reaction" } }
local CAST_STYLES = { { value = "auro", label = "AuroUI" }, { value = "blizzard", label = "Blizzard" } }
local AURA_STYLES = { { value = "blizzard", label = "Blizzard" }, { value = "auro", label = "AuroUI" } }
-- The engine's health text formats, without custom text.
local FORMATS = {}
for _, choice in ipairs(engine.UnitFrame.formats) do
    if choice.value ~= "custom" then FORMATS[#FORMATS + 1] = choice end
end
local CHOICES = { threatRole = ROLES, nameColor = NAME_COLORS, castStyle = CAST_STYLES, healthFormat = FORMATS,
    numberStyle = engine.UnitFrame.numberStyles, textStyle = engine.UnitFrame.textStyles, auraStyle = AURA_STYLES }

-- Defaults. The cast target name is the engine's cast bar's; AuroPlates' own
-- aura row is a choice, off by default: Blizzard's auras stay unless the
-- player picks AuroUI's.
local defaults = {
    width = 110, height = 10, nameFontSize = 11, textStyle = "outline",
    threatColor = true, threatRole = "auto", offTankColor = true, tappedColor = true, healthGradient = false,
    nameColor = "white", threatColors = {},
    showTarget = true, targetScale = 1, focusHighlight = true, nonTargetAlpha = 1, mouseoverHighlight = true,
    targetingMe = true,
    friendlyScale = 1, enemyScale = 1, eliteScale = 1, bossScale = 1, petScale = 1,
    friendlyNameOnly = false, idleEnemyNameOnly = false, showNpcTitle = true,
    showLevelBadge = true, showQuestMarker = true, showRaidTarget = true,
    executePercent = 0, executeColor = false,
    healthFormat = "none", numberStyle = "short",
    showCast = true, castStyle = "auro", castHeight = 14, castTarget = true,
    auraStyle = "blizzard", auraPriority = true, auraOnlyMine = true, auraDebuffs = 4, auraBuffs = 2, auraSize = 18,
    showPrediction = true, predictIncoming = true, predictAbsorbs = true, predictHealAbsorbs = true,
    predictMaxLoss = true,
    -- Mobs given their own color or size, by NPC ID (Units.lua).
    units = {},
}
for key, color in pairs(plates.COLORS) do defaults.threatColors[key] = { color[1], color[2], color[3] } end
plates.defaults = defaults

local function say(message) print("AuroPlates: " .. message) end
plates.Say = say

-- Repair ----------------------------------------------------------------------------------------

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, inner in pairs(value) do result[key] = copy(inner) end
    return result
end

local function isChoice(choices, value)
    for _, choice in ipairs(choices) do
        if choice.value == value then return true end
    end
    return false
end

local function repair(saved)
    local fixed = {}
    local function restore(key)
        saved[key] = copy(defaults[key])
        fixed[#fixed + 1] = key
    end
    for key, range in pairs(LIMITS) do
        local value = saved[key]
        if type(value) ~= "number" or value ~= value or value < range[1] or value > range[2] then restore(key) end
    end
    for key, choices in pairs(CHOICES) do
        if not isChoice(choices, saved[key]) then restore(key) end
    end
    for key, value in pairs(defaults) do
        if type(value) == "boolean" and type(saved[key]) ~= "boolean" then restore(key) end
    end
    if type(saved.units) ~= "table" then
        restore("units")
    elseif plates.RepairUnits(saved.units) then
        fixed[#fixed + 1] = "units"
    end
    if type(saved.threatColors) ~= "table" then
        restore("threatColors")
    else
        for key in pairs(plates.COLORS) do
            if not engine.Appearance.IsColor(saved.threatColors[key]) then
                saved.threatColors[key] = copy(defaults.threatColors[key])
                fixed[#fixed + 1] = "threatColors." .. key
            end
        end
    end
    if #fixed > 0 then
        table.sort(fixed)
        engine.Log:Warn(addonName, "settings.repair", "Restored defaults for damaged settings: "
            .. table.concat(fixed, ", ") .. ".")
    end
    return fixed
end
plates.Repair = function(_, saved) return repair(saved) end

-- Blizzard's nameplate settings (PLT-11) ----------------------------------------------------------
-- Account settings, read and written directly so they never drift from the
-- game's own options. Blizzard locks them in combat.

local function cvarApi(name)
    local cvars = rawget(_G, "C_CVar")
    local fn = type(cvars) == "table" and cvars[name]
    if type(fn) == "function" then return fn end
    fn = rawget(_G, name)
    if type(fn) == "function" then return fn end
end

local function cvarNumber(name)
    local get = cvarApi("GetCVar")
    if not get then return nil end
    local ok, value = pcall(get, name)
    if not ok or engine.IsSecret(value) then return nil end
    return tonumber(value)
end
plates.CVarNumber = cvarNumber

local function setCVar(name, value)
    local set = cvarApi("SetCVar")
    if not set then return false end
    if InCombatLockdown() then
        say("Blizzard locks nameplate settings during combat; nothing changed.")
        return false
    end
    local ok = pcall(set, name, tostring(value))
    return ok
end
plates.SetCVar = setCVar

-- Some of Blizzard's options are one bit of a setting; its place is in one of
-- the client's enums.
local function enumBit(enum, key, fallback)
    local values = Enum and Enum[enum]
    return type(values) == "table" and type(values[key]) == "number" and values[key] or fallback
end

-- nil when the client has no such setting.
local function cvarBit(name, bit)
    local get = cvarApi("GetCVarBitfield")
    if not get then return nil end
    local ok, value = pcall(get, name, bit)
    if not ok or value == nil or engine.IsSecret(value) then return nil end
    return value == true
end

local function setCVarBit(name, bit, on)
    local set = cvarApi("SetCVarBitfield")
    if not set then return end
    if InCombatLockdown() then return say("Blizzard locks nameplate settings during combat; nothing changed.") end
    pcall(set, name, bit, on and true or false)
end

-- Commands --------------------------------------------------------------------------------------

local function setOption(key, value)
    local ok, failure = engine:SetOption(addonName, key, value)
    if not ok then say(failure) end
    return ok
end

local function roleLabel()
    if db.threatRole == "auto" then return "automatic (" .. plates:PlayerRole() .. ")" end
    return db.threatRole
end

local NEXT_ROLE = { auto = "tank", tank = "damage", damage = "auto" }
local function setRole(argument)
    argument = (argument or ""):lower()
    if argument == "dps" or argument == "healer" then argument = "damage" end
    local role = NEXT_ROLE[argument] and argument or NEXT_ROLE[db.threatRole]
    if setOption("threatRole", role) then say("threat role: " .. roleLabel() .. ".") end
end

local function refresh()
    if not plates.active then return say("turn AuroPlates on first.") end
    say("refreshed " .. plates:RefreshAll() .. " plates.")
end

local function onCommand(rest)
    local command, argument = rest:match("^(%S*)%s*(.-)%s*$")
    command = (command or ""):lower()
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
    elseif command == "threat" then
        if setOption("threatColor", not db.threatColor) then
            say("threat colors " .. (db.threatColor and "on." or "off."))
        end
    elseif command == "role" then
        setRole(argument)
    elseif command == "refresh" or command == "reload" then
        refresh()
    elseif command == "unit" then
        plates.UnitCommand(argument)
    else
        say("use /auro plates threat, role [auto, tank or damage], unit, refresh, enable or disable.")
    end
end

-- Mobs' own colors and sizes (PLT-14): /auro plates unit color <name>, size <n>, clear, list.
function plates.UnitCommand(argument)
    local word, rest = (argument or ""):match("^(%S*)%s*(.-)%s*$")
    word = (word or ""):lower()
    local function done(entry, id)
        if not entry then return say(id) end
        if plates.active then plates:RefreshAll() end
        return entry
    end
    if word == "list" then
        local lines = plates:UnitLines()
        if #lines == 0 then return say("no mobs have their own color or size.") end
        for _, line in ipairs(lines) do say(line) end
    elseif word == "color" then
        local color = plates.UNIT_COLORS[rest:lower()]
        if not color then
            local names = {}
            for name in pairs(plates.UNIT_COLORS) do names[#names + 1] = name end
            table.sort(names)
            return say("use /auro plates unit color " .. table.concat(names, ", ") .. " (with your target).")
        end
        if done(plates:SetUnitEntry("target", "color", color)) then say("your target's kind now shows in " .. rest:lower() .. ".") end
    elseif word == "size" then
        local value = tonumber(rest)
        local limits = plates.UNIT_SCALE
        if not value or value < limits[1] or value > limits[2] then
            return say("use /auro plates unit size <" .. limits[1] .. " to " .. limits[2] .. "> (with your target).")
        end
        if done(plates:SetUnitEntry("target", "scale", value)) then
            say(string.format("your target's kind now shows at size %.2f.", value))
        end
    elseif word == "clear" then
        local ok, why = plates:SetUnitEntry("target", nil)
        if not ok then return say(why) end
        if plates.active then plates:RefreshAll() end
        say("your target's kind is back to the usual color and size.")
    else
        say("use /auro plates unit color <color>, size <n>, clear or list. Color, size and clear work on your target.")
    end
end

-- Settings --------------------------------------------------------------------------------------

local function restyle()
    if not plates.active then return end
    plates:RefreshRole()
    plates:Restyle()
end

local function setting(entry)
    if entry.key then entry.apply = entry.apply or restyle end
    return entry
end

-- A setting that needs another one on.
local function needs(entry, check, reason)
    entry.disabled = function() return not check() end
    entry.disabledReason = reason
    return setting(entry)
end

local function range(key, label, description)
    local limits = LIMITS[key]
    return setting({ type = "range", key = key, label = label, min = limits[1], max = limits[2], step = limits[3],
        description = description })
end

local function toggle(key, label, description)
    return setting({ type = "toggle", key = key, label = label, description = description })
end

local function choose(key, label, description)
    return setting({ type = "select", key = key, label = label, choices = CHOICES[key], description = description })
end

-- Looked up on each call, so a replaced InCombatLockdown (tests) is seen.
local function inCombat() return InCombatLockdown() end
local function cvarMissing(name) return function() return cvarNumber(name) == nil end end
local COMBAT = "Blizzard locks nameplate settings during combat."

local function cvarToggle(name, label, description, on, offValue)
    return { type = "toggle", label = label, description = description, hidden = cvarMissing(name),
        disabled = inCombat, disabledReason = COMBAT, whenOff = true,
        get = function()
            local value = cvarNumber(name)
            if on then return value ~= nil and value ~= offValue end
            return value == 1
        end,
        set = function(value)
            if on then setCVar(name, value and on or offValue) else setCVar(name, value and 1 or 0) end
        end }
end

local function cvarBitToggle(name, bit, label, description)
    return { type = "toggle", label = label, description = description,
        hidden = function() return cvarBit(name, bit) == nil end, disabled = inCombat, disabledReason = COMBAT,
        whenOff = true, get = function() return cvarBit(name, bit) == true end,
        set = function(value) setCVarBit(name, bit, value) end }
end

local function cvarRange(name, label, min, max, step, fallback, description)
    return { type = "range", label = label, min = min, max = max, step = step, description = description,
        hidden = cvarMissing(name), disabled = inCombat, disabledReason = COMBAT, whenOff = true,
        get = function()
            local value = cvarNumber(name) or fallback
            return math.min(max, math.max(min, math.floor(value / step + 0.5) * step))
        end,
        set = function(value) setCVar(name, value) end }
end

-- What each threat color paints, for its swatch.
local COLOR_DESCRIPTIONS = {
    secure = "Enemy bars while you, as the tank, hold aggro firmly.",
    losing = "Enemy bars while aggro is moving between players.",
    warning = "Enemy bars when your threat is close to pulling aggro.",
    aggro = "Enemy bars attacking you as damage or healer, or lost by you as the tank.",
    offTank = "Enemy bars held by another tank or your pet.",
    tapped = "Bars of enemies tagged by someone outside your group.",
    targetingMe = "The outline around enemies whose target is you.",
    execute = "Enemy bars at or below the execute line.",
}

-- Sections follow the settings rules (dev/tests/menus.lua): General, the plate's own parts, then Text,
-- Colors, Size and layout and Blizzard settings.
local settings = {
    { type = "header", label = "General" },
    toggle("friendlyNameOnly", "Name-only friendly plates",
        "Friendly plates show only the name. Auras stay as Blizzard shows them there."),
    toggle("idleEnemyNameOnly", "Name-only idle enemies",
        "Enemy NPCs out of combat and not your target show only their name, in their reaction color. "
        .. "The bar returns when they fight or you target them."),
    needs({ type = "toggle", key = "showNpcTitle", label = "NPC titles on name-only plates",
      description = "Titles such as <Innkeeper> under name-only names, from the unit's tooltip." },
      function() return db.friendlyNameOnly or db.idleEnemyNameOnly end, "Turn on a name-only option first."),

    { type = "header", label = "Target" },
    toggle("showTarget", "Highlight your target", "A bright border marks your target."),
    toggle("focusHighlight", "Highlight your focus", "Your focus gets the accent border when it is not your target."),
    range("targetScale", "Target size", "Enlarges your target's plate. Borders stay one pixel wide."),
    range("nonTargetAlpha", "Other plates' opacity", "Fades the plates that are not your target while you have one."),
    toggle("mouseoverHighlight", "Mouseover highlight", "Brightens the plate under your cursor."),
    toggle("targetingMe", "Outline enemies targeting you",
        "An outline around enemies whose target is you. Off for the tank role, where threat colors show it."),

    { type = "header", label = "Indicators" },
    toggle("showLevelBadge", "Level and classification",
        "The level beside the name in its difficulty color: + elite, R rare, ?? boss. The Aurochs "
            .. "theme shows a bull's-head badge beside the level instead: gold elite, silver rare, both for rare elite, ember boss."),
    toggle("showQuestMarker", "Quest marker", "Marks units the client says are quest objectives."),
    toggle("showRaidTarget", "Raid markers", "The skull, cross and other raid markers above the plate."),
    toggle("showPrediction", "Health prediction",
        "Incoming heals, absorbs, heal absorbs and lost maximum health on the bar."),
    range("executePercent", "Execute line (%)", "A line on enemy bars at this health. 0 turns it off."),
    needs({ type = "toggle", key = "executeColor", label = "Color bars in execute range",
      description = "Enemy bars take the Execute range color at or below the line. Hidden health is compared "
          .. "by the client, never read." },
      function() return db.executePercent > 0 end, "Set an execute line first."),

    { type = "header", label = "Cast bars" },
    toggle("showCast", "Cast bars", "Casts and channels under each plate. Off hides Blizzard's too."),
    needs({ type = "select", key = "castStyle", label = "Cast bar style", choices = CAST_STYLES,
      description = "AuroUI's matches the suite. Blizzard's is the game's own cast bar." },
      function() return db.showCast end, "Turn on Cast bars first."),
    needs({ type = "toggle", key = "castTarget", label = "Cast target name",
      description = "The name of the unit's target under the AuroUI cast bar, as the cast starts." },
      function() return db.showCast and db.castStyle == "auro" end, "Choose the AuroUI cast bar first."),
    needs({ type = "range", key = "castHeight", label = "Cast bar height", min = LIMITS.castHeight[1],
      max = LIMITS.castHeight[2], step = 1, description = "The AuroUI cast bar's height under the plate." },
      function() return db.showCast and db.castStyle == "auro" end, "Choose the AuroUI cast bar first."),

    { type = "header", label = "Auras" },
    choose("auraStyle", "Aura display",
        "Blizzard's is the game's own aura display. AuroUI's is a row of icons above the name; the game picks "
        .. "and times the auras, in combat too. Crowd control and loss of control stay Blizzard's either way."),
    needs({ type = "toggle", key = "auraPriority", label = "Highlight priority auras",
      description = "Debuffs your group can dispel and enemy buffs you can purge or steal come first, with an "
          .. "accent border." },
      function() return db.auraStyle == "auro" end, "Choose the AuroUI aura display first."),
    needs({ type = "toggle", key = "auraOnlyMine", label = "Only your debuffs",
      description = "Shows only the debuffs you and your pet cast, as Blizzard's does on enemies. Each gets a "
          .. "thin accent edge once recasting it keeps the time left." },
      function() return db.auraStyle == "auro" end, "Choose the AuroUI aura display first."),
    needs({ type = "range", key = "auraDebuffs", label = "Debuff icons", min = LIMITS.auraDebuffs[1],
      max = LIMITS.auraDebuffs[2], step = 1, description = "The most debuffs shown. 0 shows none." },
      function() return db.auraStyle == "auro" end, "Choose the AuroUI aura display first."),
    needs({ type = "range", key = "auraBuffs", label = "Buff icons", min = LIMITS.auraBuffs[1],
      max = LIMITS.auraBuffs[2], step = 1,
      description = "The most buffs shown: those you or your group can dispel, purge or steal. 0 shows none." },
      function() return db.auraStyle == "auro" end, "Choose the AuroUI aura display first."),
    needs({ type = "range", key = "auraSize", label = "Aura icon size", min = LIMITS.auraSize[1],
      max = LIMITS.auraSize[2], step = 1, description = "The size of each aura icon." },
      function() return db.auraStyle == "auro" end, "Choose the AuroUI aura display first."),

    { type = "header", label = "Text" },
    range("nameFontSize", "Name size", "The size of the name above the bar."),
    choose("textStyle", "Text style", "How the name and health text are drawn on the plate."),
    choose("healthFormat", "Health text", "Shown on the bar. Hidden health still shows; the client writes it."),
    needs({ type = "select", key = "numberStyle", label = "Numbers", choices = CHOICES.numberStyle,
      description = "How large health numbers are shortened." },
        function() return db.healthFormat ~= "none" end, "Choose a health text first."),

    { type = "header", label = "Colors" },
    toggle("threatColor", "Threat colors", "Enemy bars show your threat. Players always use class colors."),
    needs({ type = "select", key = "threatRole", label = "Threat role", choices = ROLES,
      description = "Tanks see green while holding aggro and red when they lose it; damage and healers see red "
          .. "when they pull it. Automatic follows your group role, then your specialization." },
      function() return db.threatColor end, "Turn on Threat colors first."),
    needs({ type = "toggle", key = "offTankColor", label = "Off-tank color",
      description = "As a tank, enemies held by another tank or your pet turn purple instead of red." },
      function() return db.threatColor end, "Turn on Threat colors first."),
    toggle("tappedColor", "Grey tapped enemies", "Enemies tagged by someone outside your group give you nothing."),
    toggle("healthGradient", "Health gradient",
        "NPC bars shade from green to red as health drops, in place of reaction colors. Class, tapped and threat "
        .. "colors come first. Hidden health is shaded by the client."),
    choose("nameColor", "Name color", "White, or the unit's class or reaction color."),
    { type = "subheader", label = "Chosen mobs" },
    { type = "note", label = "Chosen mobs note", text = function()
        local count = 0
        for _ in pairs(db and db.units or {}) do count = count + 1 end
        return "Give a kind of mob its own bar color or size: every copy of it matches. Target one and press Color "
            .. "my target, or use /auro plates unit color red, unit size 1.3, unit clear and unit list. "
            .. (count == 0 and "None chosen yet." or (count .. (count == 1 and " mob chosen." or " mobs chosen.")))
    end },
    { type = "button", label = "Color my target", description = "Pick a bar color for your target's kind of mob.",
      action = function()
          if not plates.NpcID("target") then return say("target a mob first.") end
          local current = plates:UnitEntry("target")
          local c = current and current.color or plates.UNIT_COLORS.red
          engine.UI.OpenColorPicker(c[1], c[2], c[3], nil, function(r, g, b)
              local entry, why = plates:SetUnitEntry("target", "color", { r, g, b })
              if not entry then return say(why) end
              if plates.active then plates:RefreshAll() end
          end, nil, "Your target's color")
      end },
    { type = "button", label = "Forget my target", description = "Your target's kind goes back to the usual color "
        .. "and size.", action = function() plates.UnitCommand("clear") end },
    { type = "button", label = "Forget all chosen mobs", confirm = true,
      description = "Every mob goes back to the usual color and size.",
      action = function()
          for id in pairs(db.units) do db.units[id] = nil end
          if plates.active then plates:RefreshAll() end
      end },
    { type = "subheader", label = "Color choices" },
}

for _, entry in ipairs(plates.COLOR_LABELS) do
    settings[#settings + 1] = setting({ type = "color", key = "threatColors." .. entry.key, label = entry.label,
        description = COLOR_DESCRIPTIONS[entry.key] })
end

for _, entry in ipairs({
    { type = "header", label = "Size and layout" },
    range("width", "Width", "The bar's width at normal size."),
    range("height", "Height", "The bar's height at normal size."),
    range("friendlyScale", "Friendly size", "For units the client says are friendly."),
    range("enemyScale", "Enemy size", "For units you can attack."),
    range("eliteScale", "Elite size", "For elite and rare enemies, on top of Enemy size."),
    range("bossScale", "Boss size", "For bosses, on top of Enemy size."),
    range("petScale", "Pet size", "For pets, guardians and totems players control."),

    { type = "header", label = "Blizzard settings" },
    { type = "note", label = "Blizzard settings note", text = "Blizzard's own nameplate options, saved by the "
        .. "game rather than your AuroUI profile. They can be changed while AuroPlates is off." },
    cvarToggle("nameplateShowEnemies", "Show enemy plates", "Plates for enemies you can attack."),
    cvarToggle("nameplateShowFriendlyPlayers", "Show friendly player plates", "Plates for friendly players."),
    cvarToggle("nameplateShowFriendlyNpcs", "Show friendly NPC plates", "Plates for friendly NPCs."),
    cvarToggle("nameplateShowEnemyMinions", "Show enemy minions", "Plates for enemy pets, guardians and totems."),
    cvarToggle("nameplateShowEnemyMinus", "Show minor enemies", "Plates for weak enemies Blizzard marks as minor."),
    cvarToggle("nameplateShowFriendlyPlayerMinions", "Show friendly minions",
        "Plates for friendly pets, guardians and totems."),
    cvarBitToggle("nameplateStackingTypes", enumBit("NamePlateStackType", "Enemy", 1), "Stack enemy plates",
        "Moves enemies' plates apart instead of letting them overlap."),
    cvarBitToggle("nameplateStackingTypes", enumBit("NamePlateStackType", "Friendly", 2), "Stack friendly plates",
        "Moves friendly plates apart instead of letting them overlap."),
    cvarRange("nameplateOverlapV", "Stacked plate spacing", 0.5, 2, 0.1, 1.1,
        "The gap between stacked plates, relative to their height. Blizzard's default is 1.1."),
    cvarRange("nameplateMaxDistance", "Plate distance", 10, 60, 1, 41,
        "How far away plates appear, in yards. The client may cap it lower."),
    cvarToggle("nameplateMinScale", "Shrink distant plates",
        "Blizzard shrinks far plates to 80%; off keeps them full size. Borders stay one pixel either way.", 0.8, 1),
    cvarRange("nameplateOccludedAlphaMult", "Opacity behind walls", 0, 1, 0.05, 0.4,
        "Fades plates of units you cannot see. Blizzard's default is 0.4."),
    -- PLT-13
    cvarToggle("nameplateShowOffscreen", "Keep plates on screen",
        "Holds plates at the edge of the screen instead of letting them leave it. Blizzard's off-screen option."),
    cvarBitToggle("nameplateThreatDisplay", enumBit("NamePlateThreatDisplay", "Progressive", 1),
        "Blizzard's aggro flare", "The animated flare Blizzard draws above an enemy's plate when your threat changes. "
            .. "It is Blizzard's threat display setting."),
}) do settings[#settings + 1] = entry end

-- Module ----------------------------------------------------------------------------------------

engine:On("MediaChanged", function() if plates.active then plates:Restyle() end end)
engine:On("ScaleChanged", function() if plates.active then plates:Restyle() end end)
-- The Aurochs theme's badges come and go with the theme.
engine:On("AppearanceChanged", function(owner) if plates.active and owner == nil then plates:Restyle() end end)

local function registerEvents()
    local function onUnit(event, unit) plates:OnUnitEvent(event, unit) end
    for _, event in ipairs(plates.UNIT_EVENTS) do handle:RegisterEvent(event, onUnit) end
    handle:RegisterEvent("NAME_PLATE_UNIT_ADDED", function(_, unit) plates:Attach(unit) end)
    handle:RegisterEvent("NAME_PLATE_UNIT_REMOVED", function(_, unit) plates:Detach(unit) end)
    handle:RegisterEvent("PLAYER_ENTERING_WORLD", function() plates:RefreshAll() end)
    handle:RegisterEvent("PLAYER_SOFT_INTERACT_CHANGED", function()
        handle:Coalesce("soft", function() plates:RefreshAll() end, 0)
    end)
    for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED" }) do
        handle:RegisterEvent(event, function() plates:UpdateTargets() end)
    end
    handle:RegisterEvent("UPDATE_MOUSEOVER_UNIT", function() plates:UpdateMouseover() end)
    handle:RegisterEvent("QUEST_LOG_UPDATE", function()
        handle:Coalesce("quest", function() plates:UpdateAll("quest") end, 0.1)
    end)
    handle:RegisterEvent("RAID_TARGET_UPDATE", function() plates:UpdateAll("marker") end)
    -- Difficulty colors follow your level.
    for _, event in ipairs({ "PLAYER_LEVEL_UP", "PLAYER_LEVEL_CHANGED" }) do
        handle:RegisterEvent(event, function() handle:Coalesce("level", function() plates:UpdateAll() end, 0) end)
    end
    -- Your role and combat decide which threat colors apply.
    for _, event in ipairs({ "PLAYER_ROLES_ASSIGNED", "GROUP_ROSTER_UPDATE", "PLAYER_SPECIALIZATION_CHANGED",
        "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do
        handle:RegisterEvent(event, function()
            handle:Coalesce("role", function()
                plates:RefreshRole()
                plates:UpdateAll("threat")
            end, 0)
        end)
    end
end

local function apply(on)
    plates.active = on
    if on then
        plates.version = (plates.version or 0) + 1
        plates:RefreshRole()
        registerEvents()
    end
    plates:RefreshAll()
end

handle = engine:RegisterModule(addonName, {
    title = "Nameplates",
    minApi = 1,
    version = 1,
    enabledByDefault = false,
    appearance = true,
    -- Blizzard's nameplate settings cannot change in combat (review decision 4).
    secure = true,
    defaults = defaults,
    category = "Interface",
    command = "plates",
    description = "Flat plates with role-aware threat colors, target emphasis and name-only plates.",
    settings = settings,
    conflicts = { "ElvUI", "Plater", "Kui_Nameplates", "TidyPlates_ThreatPlates", "Platynator" },
    about = "Flat nameplates with role-aware threat colors. Blizzard's auras (or an optional AuroUI aura row), "
        .. "widgets and icons stay; turning it off gives Blizzard's plates back.",
    controls = {
        { label = function() return "Refresh plates" end, action = refresh,
          description = "Draws every visible nameplate again. Also /auro plates refresh." },
        { label = function() return db and db.threatColor and "Threat colors off" or "Threat colors on" end,
          action = function() onCommand("threat") end },
    },
    selfTest = function(add)
        local n = 0
        for _ in pairs(plates.overlays or {}) do n = n + 1 end
        add("pass", string.format("%d nameplates are styled.", n))
        local missing = plates:CountMissing()
        if missing > 0 then add("fail", string.format("%d nameplates on screen were missed.", missing)) end
    end,
    setup = function(saved)
        repair(saved)
        db = saved
        plates.db, plates.handle = saved, handle
    end,
    onEnable = function() apply(true) end,
    onDisable = function() apply(false) end,
    onProfile = function(saved)
        repair(saved)
        db = saved
        plates.db = saved
        if plates.active then
            plates:RefreshRole()
            plates:Restyle()
        end
    end,
    onCommand = onCommand,
})

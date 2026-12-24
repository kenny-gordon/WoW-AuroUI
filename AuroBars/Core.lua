-- AuroBars: settings, repair, commands and module registration (/auro bars).
-- Bars.lua puts Blizzard's buttons on AuroBars' bars, Buttons.lua styles
-- them and Hotkeys.lua shortens their key text. Status.lua draws the XP,
-- reputation and honor bars, Menus.lua places the micro menu and bag bar,
-- LootRolls.lua the loot rolls, Durability.lua the armor damage figure
-- and vehicle seats, Fade.lua fades the bars and menus. Changes to the bars wait for combat to end.
local addonName, bars = ...
local engine = AuroEngine
local db, handle

local LIMITS = {
    buttonSize = { 20, 64 }, barSpacing = { 0, 20 }, rowSpacing = { 0, 20 }, bottomOffset = { 0, 250 },
    hotkeySize = { 6, 24 }, countSize = { 6, 24 }, nameSize = { 6, 24 }, cooldownSize = { 6, 32 },
    emptyAlpha = { 0, 100 }, fadeIn = { 0, 2 }, fadeOut = { 0, 2 }, fadeDelay = { 0, 5 },
    menuSize = { 16, 64 }, menuSpacing = { 0, 20 },
}
local FADE_ALPHA = { 0, 100 }
-- The status bars and menus: kind and limits of each setting, for repair.
local EXTRA_SCHEMA = {
    status = { enabled = "boolean", xp = "boolean", reputation = "boolean", honor = "boolean", rested = "boolean",
        questXP = "boolean", autoWatch = "boolean", moved = "boolean", classColor = "boolean",
        width = { 0, 1200 }, height = { 4, 30 }, spacing = { 0, 10 } },
    micro = { enabled = "boolean", backdrop = "boolean", moved = "boolean" },
    bags = { enabled = "boolean", backdrop = "boolean", moved = "boolean" },
    totem = { enabled = "boolean", backdrop = "boolean", moved = "boolean" },
    loot = { enabled = "boolean", moved = "boolean" },
    durability = { enabled = "boolean", moved = "boolean" },
    seats = { enabled = "boolean", moved = "boolean" },
}
local BAR_LIMITS = { buttons = { 1, 12 }, rows = { 1, 12 }, size = { 0, 64 }, padding = { 0, 20 },
    emptyAlpha = { -1, 100 }, alpha = { 0, 100 } }
local FLAGS = { "shortHotkeys", "equippedBorder", "desaturate", "showHotkeys", "showMacroNames", "skinExtra" }
local SCALE = { 0.5, 2 }

local SHOW = {
    { value = "always", label = "Always" },
    { value = "combat", label = "Only in combat" },
    { value = "nocombat", label = "Only out of combat" },
    { value = "custom", label = "Custom condition" },
    { value = "hidden", label = "Never" },
}
local GROW_H = { { value = "RIGHT", label = "Right" }, { value = "LEFT", label = "Left" } }
local GROW_V = { { value = "DOWN", label = "Down" }, { value = "UP", label = "Up" } }
local FLYOUT = { { value = "UP", label = "Up" }, { value = "DOWN", label = "Down" },
    { value = "LEFT", label = "Left" }, { value = "RIGHT", label = "Right" } }
bars.SHOW, bars.FLYOUT = SHOW, FLYOUT

-- One bar's settings; the Aurochs layout's positions are computed (Bars.lua).
local function bar(overrides)
    local cfg = {
        enabled = true, buttons = 12, rows = 1, size = 0, padding = 4, scale = 1, growH = "RIGHT", growV = "DOWN",
        show = "always", showCondition = "", hideVehicle = false, flyout = "UP", moved = false, emptyAlpha = -1,
        fade = "never", fadeAlpha = 0, fadeCondition = "", alpha = 100,
        position = { point = "BOTTOM", x = 0, y = 12 },
    }
    for key, value in pairs(overrides or {}) do cfg[key] = value end
    return cfg
end

local defaults = {
    shortHotkeys = true,
    -- Buttons (Buttons.lua).
    skin = "flat", equippedBorder = true, rangeTint = "icon", desaturate = true,
    showHotkeys = true, showMacroNames = true, skinExtra = true,
    hotkeySize = 11, countSize = 12, nameSize = 10, cooldownSize = 14, cooldownNumbers = "blizzard",
    emptyAlpha = 50,
    -- Fading (Fade.lua): shared times in seconds.
    fadeIn = 0.2, fadeOut = 0.4, fadeDelay = 0.5,
    -- The progress bars (Status.lua): experience, reputation and honor above the action bars.
    -- They step aside while the Info Panel shows progress bars of its own (Aurochs).
    status = {
        enabled = true, xp = true, reputation = true, honor = true, rested = true, questXP = true,
        classColor = false,
        autoWatch = false, width = 0, height = 10, spacing = 2, text = "hover", format = "both",
        fade = "never", fadeAlpha = 0, fadeCondition = "", moved = false,
        position = { point = "BOTTOM", x = 0, y = 12 },
    },
    -- Blizzard's micro menu and bag bar (Menus.lua), in Blizzard's corner.
    -- Looks (BAR-09): game icons and flat bag squares in even rows
    -- of menuSize and menuSpacing (Match bar 1's buttons off, the default; on: bar
    -- 1's size and spacing). In Aurochs, faded to nothing until the pointer is over
    -- them (BAR-07); they stay clickable. Classic and Modern always show them, as
    -- Blizzard's own do (Fade.lua).
    micro = { enabled = true, look = "icons", scale = 1, backdrop = false, fade = "mouseover", fadeAlpha = 0, fadeCondition = "",
        moved = false, position = { point = "BOTTOMRIGHT", x = -2, y = 66 } },
    bags = { enabled = true, look = "flat", scale = 0.6, backdrop = false, fade = "mouseover", fadeAlpha = 0, fadeCondition = "",
        moved = false, position = { point = "BOTTOMRIGHT", x = -2, y = 22 } },
    -- The shaman totem bar (BAR-15), in the bottom stack above the pet bar.
    totem = { enabled = true, scale = 1, backdrop = false, fade = "never", fadeAlpha = 0, fadeCondition = "",
        moved = false, position = { point = "BOTTOM", x = 0, y = 12 } },
    -- Blizzard's need, greed and pass windows (LootRolls.lua), right of the target frame.
    loot = { enabled = true, moved = false, position = { point = "BOTTOMRIGHT", x = -98, y = 12 } },
    -- Blizzard's armor damage figure (Durability.lua), above the right-edge columns.
    durability = { enabled = true, moved = false, position = { point = "RIGHT", x = -4, y = -284 } },
    -- Blizzard's vehicle seats (Durability.lua), beside those columns.
    seats = { enabled = true, moved = false, position = { point = "BOTTOMRIGHT", x = -98, y = 94 } },
    menuMatch = false, menuSize = 28, menuSpacing = 2,
    -- The default layout: three rows from 12 to 144 above the bottom panel, the
    -- top level with the chat panel and the player and target frames, the
    -- bottom level with the chat panel (Dock.lua in AuroChat, Frame.lua in AuroFrames).
    buttonSize = 40, barSpacing = 4, rowSpacing = 6, bottomOffset = 12,
    bars = {
        -- Bar 1's empty buttons fainter than the rest.
        ["1"] = bar({ emptyAlpha = 35, pagePossess = true, pageArrows = true, pageStance = true,
            pageAlt = 0, pageCtrl = 0, pageShift = 0, pageCustom = "" }), ["2"] = bar(), ["3"] = bar(),
        -- Kept as first released, though the bars now stand at the bottom (ComputeDefaults):
        -- saved positions leave out what matches these, so changing them would shift bars players moved.
        ["4"] = bar({ rows = 12, position = { point = "RIGHT", x = -4, y = 22 } }),
        ["5"] = bar({ rows = 12, position = { point = "RIGHT", x = -48, y = 22 } }),
        ["6"] = bar({ enabled = false }), ["7"] = bar({ enabled = false }), ["8"] = bar({ enabled = false }),
        pet = bar({ size = 30 }), stance = bar({ size = 30 }), vehicle = bar({ size = 36 }),
    },
}
bars.defaultSettings = defaults

local function apply() bars:Apply() end

-- Repair -----------------------------------------------------------------------------------------

local function inRange(value, range, whole)
    return type(value) == "number" and value == value and value >= range[1] and value <= range[2]
        and (not whole or value % 1 == 0)
end

local function isChoice(choices, value)
    for _, choice in ipairs(choices) do if choice.value == value then return true end end
    return false
end

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, inner in pairs(value) do result[key] = copy(inner) end
    return result
end

-- A damaged saved value goes back to its default and is logged.
local repairFade
local function repair(saved)
    local fixed = {}
    local function reset(target, key, default, label)
        target[key] = copy(default)
        fixed[#fixed + 1] = label
    end
    function repairFade(cfg, base, path)
        if not isChoice(bars.FADE_MODES, cfg.fade) then reset(cfg, "fade", base.fade, path .. "fade") end
        if not inRange(cfg.fadeAlpha, FADE_ALPHA, true) then reset(cfg, "fadeAlpha", base.fadeAlpha, path .. "fadeAlpha") end
        if type(cfg.fadeCondition) ~= "string" then reset(cfg, "fadeCondition", "", path .. "fadeCondition") end
    end
    for key, range in pairs(LIMITS) do
        local whole = not key:match("^fade")
        if not inRange(saved[key], range, whole) then reset(saved, key, defaults[key], key) end
    end
    for _, name in ipairs(FLAGS) do
        if type(saved[name]) ~= "boolean" then reset(saved, name, defaults[name], name) end
    end
    for name, choices in pairs({ skin = bars.SKINS, rangeTint = bars.RANGE_TINTS, cooldownNumbers = bars.COOLDOWN_NUMBERS }) do
        if not isChoice(choices, saved[name]) then reset(saved, name, defaults[name], name) end
    end
    if type(saved.bars) ~= "table" then reset(saved, "bars", defaults.bars, "bars") end
    for key, base in pairs(defaults.bars) do
        local cfg = saved.bars[key]
        if type(cfg) ~= "table" then
            reset(saved.bars, key, base, "bars." .. key)
        else
            for name, range in pairs(BAR_LIMITS) do
                if not inRange(cfg[name], range, true) then reset(cfg, name, base[name], "bars." .. key .. "." .. name) end
            end
            if not inRange(cfg.scale, SCALE) then reset(cfg, "scale", base.scale, "bars." .. key .. ".scale") end
            for name, choices in pairs({ show = SHOW, growH = GROW_H, growV = GROW_V, flyout = FLYOUT }) do
                if not isChoice(choices, cfg[name]) then reset(cfg, name, base[name], "bars." .. key .. "." .. name) end
            end
            for _, name in ipairs({ "enabled", "hideVehicle", "moved" }) do
                if type(cfg[name]) ~= "boolean" then reset(cfg, name, base[name], "bars." .. key .. "." .. name) end
            end
            if type(cfg.showCondition) ~= "string" then reset(cfg, "showCondition", "", "bars." .. key .. ".showCondition") end
            -- Bar 1's paging (BAR-18).
            if base.pagePossess ~= nil then
                for _, name in ipairs({ "pagePossess", "pageArrows", "pageStance" }) do
                    if type(cfg[name]) ~= "boolean" then reset(cfg, name, base[name], "bars." .. key .. "." .. name) end
                end
                for _, name in ipairs({ "pageAlt", "pageCtrl", "pageShift" }) do
                    if not inRange(cfg[name], { 0, 6 }, true) then reset(cfg, name, base[name], "bars." .. key .. "." .. name) end
                end
                if type(cfg.pageCustom) ~= "string" then reset(cfg, "pageCustom", "", "bars." .. key .. ".pageCustom") end
            end
            repairFade(cfg, base, "bars." .. key .. ".")
            if not engine.Layout:IsValidPosition(cfg.position) then
                reset(cfg, "position", base.position, "bars." .. key .. ".position")
                cfg.moved = false
            end
        end
    end
    for key, schema in pairs(EXTRA_SCHEMA) do
        local base = defaults[key]
        if type(saved[key]) ~= "table" then reset(saved, key, base, key) end
        local cfg = saved[key]
        for name, kind in pairs(schema) do
            local bad
            if kind == "boolean" then bad = type(cfg[name]) ~= "boolean" else bad = not inRange(cfg[name], kind, true) end
            if bad then reset(cfg, name, base[name], key .. "." .. name) end
        end
        if base.scale and not inRange(cfg.scale, SCALE) then reset(cfg, "scale", base.scale, key .. ".scale") end
        local looks = (key == "micro" and bars.MICRO_LOOKS) or (key == "bags" and bars.BAG_LOOKS)
        if looks and not isChoice(looks, cfg.look) then reset(cfg, "look", base.look, key .. ".look") end
        if key == "status" then
            if not isChoice(bars.STATUS_TEXT, cfg.text) then reset(cfg, "text", base.text, "status.text") end
            if not isChoice(bars.STATUS_FORMATS, cfg.format) then reset(cfg, "format", base.format, "status.format") end
        end
        if base.fade then repairFade(cfg, base, key .. ".") end
        if not engine.Layout:IsValidPosition(cfg.position) then
            reset(cfg, "position", base.position, key .. ".position")
            cfg.moved = false
        end
    end
    -- The Info Panel shows its own progress bars now; the old "along AuroPanel" choice is gone.
    saved.status.placement, saved.statusOwned = nil, nil
    -- The micro menu and bag bar use their own size (28) by default,
    -- not bar 1's. Profiles from before get that once; a choice made since sticks.
    if not saved.menuOwned then
        saved.menuOwned = true
        saved.menuMatch = false
    end
    if #fixed > 0 then
        engine.Log:Warn(addonName, "settings.repair", "Restored defaults for damaged settings: "
            .. table.concat(fixed, ", ") .. ".")
    end
    return fixed
end
bars.Repair = function(_, saved) return repair(saved) end

-- The first time: Blizzard's own bar toggles (Options > Action Bars) turn on
-- bars 6 to 8, so switching to AuroBars keeps the player's extra bars.
local function seed(saved)
    if saved.seeded then return end
    saved.seeded = true
    if type(GetActionBarToggles) ~= "function" then return end
    local toggles = { pcall(GetActionBarToggles) }
    if not toggles[1] then return end
    for i = 6, 8 do
        if toggles[i] == true then saved.bars[tostring(i)].enabled = true end
    end
end

-- Press and hold casting ----------------------------------------------------------------------
-- Blizzard's option (Options > Combat); with Blizzard's buttons it just works.

bars.HOLD_CVAR = "ActionButtonUseKeyHeldSpell"
local function readHold()
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    if type(get) ~= "function" then return nil end
    local ok, value = pcall(get, bars.HOLD_CVAR)
    if ok and not engine.IsSecret(value) and value ~= nil then return value == "1" or value == true end
end
local function setHold(on)
    local set = C_CVar and C_CVar.SetCVar or SetCVar
    if type(set) ~= "function" or readHold() == nil then return end
    pcall(set, bars.HOLD_CVAR, on and "1" or "0")
end

-- Commands -------------------------------------------------------------------------------------

local function resetPositions()
    if handle:Report(engine.Layout:Reset(addonName)) then print("AuroBars: positions reset.") end
end

-- A command cannot open Quick Keybind safely, only a click can: it shows the
-- page with the button.
local function openKeybind()
    if InCombatLockdown() then return print("AuroBars: Quick Keybind opens after combat.") end
    if not handle:IsEnabled() then return print("AuroBars: turn AuroBars on first.") end
    if not bars.KeybindButton() then return print("AuroBars: this client has no Quick Keybind mode.") end
    engine:ToggleOptions(true)
    engine:SelectOptionsPage(addonName)
    print("AuroBars: click Keybinds at the top of the Action Bars page.")
end

local function onCommand(rest)
    local command = rest:lower()
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
    elseif command == "reset" then
        resetPositions()
    elseif command == "bind" then
        openKeybind()
    else
        print("AuroBars: use /auro bars enable, disable, reset or bind. Move bars with /auro unlock.")
    end
end

-- Settings -------------------------------------------------------------------------------------

-- A section's on switch is never locked by its own section (the engine locks
-- every row while AuroBars is off).
local function never() return false end
local editing = "1"

-- Sections follow the settings rules (dev/tests/menus.lua): General, Bars, Status bars, Micro menu and
-- bags, then Text, Size and layout, Visibility and Blizzard settings.
local percent = function(value) return value .. "%" end
local settings = {
    { type = "header", label = "General" },
    { type = "select", key = "skin", label = "Button style", apply = apply,
      choices = function() return bars:SkinChoices() end,
      description = "Flat: square buttons with a 1 px border. Masque shows when it is installed." },
    { type = "toggle", key = "skinExtra", label = "Style Blizzard's extra buttons", apply = apply,
      description = "The extra action, zone ability, vehicle and possess buttons get the same style." },
    { type = "toggle", key = "equippedBorder", label = "Green border on equipped items", apply = apply,
      description = "Buttons holding an item you are wearing, such as a trinket, get a green border." },
    { type = "select", key = "rangeTint", label = "Out of range", choices = bars.RANGE_TINTS, apply = apply,
      description = "Turn the icon red, or only the hotkey as Blizzard does. Out of power stays Blizzard's blue." },
    { type = "toggle", key = "desaturate", label = "Grey out long cooldowns", apply = apply,
      description = "Icons turn grey while on a cooldown longer than the global cooldown." },
    { type = "range", key = "emptyAlpha", label = "Empty buttons", min = 0, max = 100, step = 5, apply = apply,
      format = percent,
      description = "Opacity of empty buttons; 0 hides them as Blizzard does. They show fully while you drag a spell." },
    { type = "header", label = "Bars" },
}

-- Fading settings for one bar, the status bars or a menu. actionBar: the
-- help speaks of buttons and dragging spells; the others' of pointing at it.
local function addFade(add, cfg, disabled, offReason, actionBar)
    local fadeHelp = actionBar and "Fade out while nothing needs it; it stays clickable. Dragging a spell shows it at once."
        or "Fade out while nothing needs it; pointing at it brings it back."
    local alphaHelp = actionBar and "How visible it stays while faded. 0 is invisible but still clickable."
        or "How visible it stays while faded. 0 is invisible."
    add({ type = "select", key = "fade", label = "Fade", choices = bars.FADE_MODES, description = fadeHelp })
    add({ type = "range", key = "fadeAlpha", label = "Faded opacity", min = 0, max = 100, step = 5,
          format = percent, description = alphaHelp,
          disabled = function() return disabled() or cfg().fade == "never" end })
    add({ type = "text", key = "fadeCondition", label = "Fade condition", maxLetters = 200, advanced = true,
          description = "A macro condition that shows it, e.g. [mod:shift][harm,exists]show;fade.",
          validate = function(value)
              if value == "" or type(SecureCmdOptionParse) ~= "function" then return true end
              return pcall(SecureCmdOptionParse, value), "That condition could not be read."
          end,
          disabled = function() return disabled() or cfg().fade ~= "custom" end,
          disabledReason = function()
              if not disabled() then return "Set Fade to Custom condition first." end
              return type(offReason) == "function" and offReason() or offReason
          end })
end

local function barChoices()
    local choices = {}
    for _, spec in ipairs(bars.SPECS) do
        if bars:Available(spec.key) then choices[#choices + 1] = { value = spec.key, label = spec.label } end
    end
    if #choices == 0 then choices[1] = { value = "1", label = "Bar 1" } end
    return choices
end
settings[#settings + 1] = { type = "select", label = "Edit bar", choices = barChoices,
    description = "Choose the bar whose settings show below.",
    get = function() return editing end,
    set = function(value)
        editing = value
        engine:RefreshOptions()
    end }

local SHAPE_KEYS = { buttons = true, rows = true, size = true, padding = true, scale = true, growH = true, growV = true }
local SHAPE_REASON = "Blizzard's layouts use Blizzard's bar shape; pick Aurochs to change this."
local function blizzardShape() return engine.Layout:IsBlizzard() end

for _, spec in ipairs(bars.SPECS) do
    local key = spec.key
    local path = "bars." .. key .. "."
    local function hidden() return editing ~= key end
    local function barOff() return not db.bars[key].enabled end
    local barReason = "Turn on Show " .. spec.label .. " first."
    local function add(setting)
        local shape = SHAPE_KEYS[setting.key]
        setting.key = path .. setting.key
        setting.apply = setting.apply or apply
        setting.hidden = hidden
        setting.disabled = setting.disabled or barOff
        setting.disabledReason = setting.disabledReason or barReason
        if shape then
            -- Classic and Modern use Blizzard's bar shape; the setting stays saved for Aurochs.
            local off, reason = setting.disabled, setting.disabledReason
            setting.disabled = function() return off() or blizzardShape() end
            setting.disabledReason = function() return off() and reason or SHAPE_REASON end
        end
        settings[#settings + 1] = setting
    end
    local function subheader(label)
        settings[#settings + 1] = { type = "subheader", label = spec.label .. ": " .. label, hidden = hidden }
    end
    add({ type = "toggle", key = "enabled", label = "Show " .. spec.label, disabled = never,
          description = "Off hides this bar; its buttons keep their actions." })
    subheader("buttons and size")
    if not spec.single and not spec.stance then
        add({ type = "range", key = "buttons", label = "Buttons", min = 1, max = spec.count, step = 1,
              description = "How many of the bar's buttons show." })
    end
    if not spec.single then
        add({ type = "range", key = "rows", label = "Rows", min = 1, max = 12, step = 1,
              description = "The buttons wrap into this many rows." })
    end
    add({ type = "range", key = "size", label = "Button size", min = 0, max = 64, step = 1,
          description = "0 uses the shared button size." })
    if not spec.single then
        add({ type = "range", key = "padding", label = "Button spacing", min = 0, max = 20, step = 1,
              description = "The gap between this bar's buttons." })
    end
    add({ type = "range", key = "scale", label = "Scale", min = SCALE[1], max = SCALE[2], step = 0.05,
          format = function(value) return math.floor(value * 100 + 0.5) .. "%" end,
          description = "Grows or shrinks the whole bar, text included." })
    if not spec.single then
        add({ type = "select", key = "growH", label = "Buttons fill toward", choices = GROW_H, advanced = true,
              description = "The side the first button sits on." })
        add({ type = "select", key = "growV", label = "Rows grow", choices = GROW_V, advanced = true,
              description = "Whether new rows go above or below the first." })
    end
    if spec.page then
        add({ type = "range", key = "emptyAlpha", label = "Empty buttons", min = -1, max = 100, step = 1,
              format = function(value) return value < 0 and "Shared" or (value .. "%") end,
              description = "This bar's own opacity for empty buttons; Shared uses the one in General." })
        add({ type = "select", key = "flyout", label = "Flyout direction", choices = FLYOUT, advanced = true,
              description = "Where flyout menus, such as portals, open from this bar." })
    end
    if spec.paging then
        -- BAR-18: which rules turn bar 1's page; the defaults are Blizzard's.
        subheader("paging")
        local function custom() return barOff() or db.bars[key].pageCustom:match("%S") ~= nil end
        local function customReason() return barOff() and barReason or "Clear Custom paging to use the rules." end
        add({ type = "toggle", key = "pagePossess", label = "Vehicle, possess and override actions",
              description = "The bar shows a vehicle's, possessed creature's or special encounter's actions.",
              disabled = custom, disabledReason = customReason })
        add({ type = "toggle", key = "pageArrows", label = "Follow the action bar page",
              description = "Shift+number keys and the page arrows turn the bar to pages 2 to 6.",
              disabled = custom, disabledReason = customReason })
        add({ type = "toggle", key = "pageStance", label = "Stance and form pages",
              description = "Stances, forms and stealth give the bar their own page, as Blizzard's.",
              disabled = custom, disabledReason = customReason })
        for _, modifier in ipairs(bars.PAGE_MODIFIERS) do
            local name = modifier.mod:sub(1, 1):upper() .. modifier.mod:sub(2)
            add({ type = "range", key = modifier.key, label = name .. " held", min = 0, max = 6, step = 1,
                  advanced = true, disabled = custom, disabledReason = customReason,
                  format = function(value) return value == 0 and "None" or ("Page " .. value) end,
                  description = "While " .. name .. " is held, the bar shows this page. None leaves " .. name
                      .. " alone." })
        end
        add({ type = "text", key = "pageCustom", label = "Custom paging", maxLetters = 250, advanced = true,
              description = "Your own macro conditions in place of the rules above, e.g. "
                  .. "[mod:alt]2;[combat]3;1. \"possess\" shows vehicle actions. Empty uses the rules.",
              validate = function(value)
                  if value == "" or type(SecureCmdOptionParse) ~= "function" then return true end
                  return pcall(SecureCmdOptionParse, value), "That condition could not be read."
              end })
    end
    subheader("visibility")
    add({ type = "select", key = "show", label = "Show", choices = SHOW,
          description = "When the bar shows: always, in combat, with a target, and so on." })
    add({ type = "text", key = "showCondition", label = "Show condition", maxLetters = 200, advanced = true,
          description = "A macro condition, e.g. [combat][harm,exists]show;hide.",
          validate = function(value)
              if value == "" or type(SecureCmdOptionParse) ~= "function" then return true end
              return pcall(SecureCmdOptionParse, value), "That condition could not be read."
          end,
          disabled = function() return barOff() or db.bars[key].show ~= "custom" end,
          disabledReason = function() return barOff() and barReason or "Set Show to Custom condition first." end })
    add({ type = "toggle", key = "hideVehicle", label = "Hide in vehicles",
          description = "The bar hides while Blizzard's vehicle bar is up." })
    add({ type = "range", key = "alpha", label = "Opacity", min = 0, max = 100, step = 5, format = percent,
          description = "How visible the whole bar is. Fading works on top of this; the bar stays clickable." })
    addFade(add, function() return db.bars[key] end, barOff, barReason, true)
end

-- Status bars, menus and the shared sections ------------------------------------------------------

local function section(path, disabledFn, offReason)
    return function(setting)
        setting.key = path .. setting.key
        setting.apply = setting.apply or apply
        setting.disabled = setting.disabled or disabledFn
        setting.disabledReason = setting.disabledReason or offReason
        settings[#settings + 1] = setting
    end
end

settings[#settings + 1] = { type = "header", label = "Progress bars" }
-- The module that shows the bars controls them: while the Info Panel shows its own, these wait.
local VIA_PANEL = "The Info Panel shows the progress bars. Change them in Info Panel > Progress bars."
local function statusOff() return bars.StatusViaPanel() or not db.status.enabled end
local function statusReason()
    if bars.StatusViaPanel() then return VIA_PANEL end
    return "Turn on Show progress bars first."
end
local STATUS_OFF = statusReason
local addStatus = section("status.", statusOff, STATUS_OFF)
addStatus({ type = "toggle", key = "enabled", label = "Show progress bars",
    disabled = function() return bars.StatusViaPanel() end, disabledReason = VIA_PANEL,
    description = "Experience, reputation and honor above the action bars. Blizzard's bars stay parked "
        .. "while these run. While the Info Panel shows its progress bars, these step aside." })
settings[#settings + 1] = { type = "subheader", label = "Bars shown" }
addStatus({ type = "toggle", key = "xp", label = "Experience", description = "Below the level cap." })
addStatus({ type = "toggle", key = "classColor", label = "Class-colored experience",
    description = "The experience you have earned takes your class color instead of purple." })
addStatus({ type = "toggle", key = "rested", label = "Rested experience",
    description = "A lighter band for the rested bonus on the experience bar." })
addStatus({ type = "toggle", key = "questXP", label = "Quest experience",
    description = "A band for the experience waiting in quests you can turn in." })
addStatus({ type = "toggle", key = "reputation", label = "Reputation",
    description = "The faction chosen to show on the experience bar in the reputation window." })
addStatus({ type = "toggle", key = "autoWatch", label = "Follow your latest reputation",
    description = "Switches the watched faction as you gain reputation." })
addStatus({ type = "toggle", key = "honor", label = "Honor",
    description = "Honor toward your next rank, once you reach the level cap." })
settings[#settings + 1] = { type = "subheader", label = "Text and size" }
addStatus({ type = "select", key = "text", label = "Text", choices = bars.STATUS_TEXT,
    description = "When the numbers show on the bars. Hovering a bar always shows its full numbers." })
addStatus({ type = "select", key = "format", label = "Text format", choices = bars.STATUS_FORMATS,
    description = "Current and maximum, percent, or what is left." })
addStatus({ type = "range", key = "width", label = "Width", min = 0, max = 1200, step = 10,
    description = "0 follows bar 1's width." })
addStatus({ type = "range", key = "height", label = "Bar height", min = 4, max = 30, step = 1,
    description = "How thick each progress bar is." })
addStatus({ type = "range", key = "spacing", label = "Space between bars", min = 0, max = 10, step = 1, advanced = true,
    description = "The gap between stacked progress bars." })
addFade(addStatus, function() return db.status end, statusOff, STATUS_OFF)

settings[#settings + 1] = { type = "header", label = "Micro menu, bags and totems" }
for _, menu in ipairs({ { "micro", "Micro menu" }, { "bags", "Bag bar" }, { "totem", "Totem bar" } }) do
    local key, label = menu[1], menu[2]
    local function menuOff() return not db[key].enabled end
    local menuReason = "Turn on Place Blizzard's " .. label:lower() .. " first."
    local addMenu = section(key .. ".", menuOff, menuReason)
    settings[#settings + 1] = { type = "subheader", label = label }
    addMenu({ type = "toggle", key = "enabled", label = "Place Blizzard's " .. label:lower(), disabled = never,
        description = "AuroBars places it (move it with /auro unlock). Off: Blizzard's place." })
    if key == "micro" then
        addMenu({ type = "select", key = "look", label = "Micro button look", choices = bars.MICRO_LOOKS,
            description = "Game icons: square icons in an even row, like the action bars (your portrait for the "
                .. "character sheet). Blizzard's art keeps Blizzard's pictures, in a flat frame or as they are." })
    elseif key == "bags" then
        addMenu({ type = "select", key = "look", label = "Bag button look", choices = bars.BAG_LOOKS,
            description = "Flat squares in an even row, the backpack first, or Blizzard's bag bar." })
    end
    local function rowShape() return key ~= "totem" and bars:MenuLook(key) ~= "blizzard"
        and (key == "bags" or bars:MenuLook(key) == "icons") end
    addMenu({ type = "range", key = "scale", label = label .. " scale", min = SCALE[1], max = SCALE[2], step = 0.05,
        format = function(value) return math.floor(value * 100 + 0.5) .. "%" end,
        hidden = function() return rowShape() or engine.Layout:IsBlizzard() end,
        description = "Grows or shrinks the " .. label:lower() .. "." })
    addMenu({ type = "toggle", key = "backdrop", label = label .. " backdrop",
        description = "A panel behind the " .. label:lower() .. " in the suite's colors." })
    addFade(function(setting)
        setting.label = label .. ": " .. setting.label:lower()
        addMenu(setting)
    end, function() return db[key] end, menuOff, menuReason)
    if key == "bags" then
        -- One size for both even rows, so the micro icons and bags match.
        local function noRow()
            return not ((db.micro.enabled and db.micro.look == "icons") or (db.bags.enabled and db.bags.look == "flat"))
        end
        local noRowReason = "Choose Game icons or Flat squares first."
        local function matched() return noRow() or db.menuMatch ~= false end
        local matchedReason = function()
            if noRow() then return noRowReason end
            return "Turn off Match bar 1's buttons first."
        end
        settings[#settings + 1] = { type = "toggle", key = "menuMatch", label = "Match bar 1's buttons",
            apply = apply, disabled = noRow, disabledReason = noRowReason,
            description = "Game icons and flat bag squares take bar 1's button size and spacing." }
        settings[#settings + 1] = { type = "range", key = "menuSize", label = "Menu and bag button size",
            min = LIMITS.menuSize[1], max = LIMITS.menuSize[2], step = 1, apply = apply, disabled = matched,
            disabledReason = matchedReason, advanced = true,
            description = "Game icons and flat bag squares line up at this size." }
        settings[#settings + 1] = { type = "range", key = "menuSpacing", label = "Menu and bag button spacing",
            min = LIMITS.menuSpacing[1], max = LIMITS.menuSpacing[2], step = 1, apply = apply, disabled = matched,
            disabledReason = matchedReason, advanced = true, description = "The gap between those buttons." }
    end
end

settings[#settings + 1] = { type = "header", label = "Loot rolls" }
settings[#settings + 1] = { type = "toggle", key = "loot.enabled", label = "Move loot rolls off the bars", apply = apply,
    description = "The need, greed and pass windows show right of the target frame (move them with /auro unlock). "
        .. "Off: Blizzard's place, over the action bars." }

settings[#settings + 1] = { type = "header", label = "Armor damage" }
settings[#settings + 1] = { type = "toggle", key = "durability.enabled", label = "Move armor damage off the bars",
    apply = apply, description = "The small armored figure that shows while your gear is damaged or broken sits above the "
        .. "right-hand bars (move it with /auro unlock). Off: Blizzard's place, over those bars." }
settings[#settings + 1] = { type = "toggle", key = "seats.enabled", label = "Move vehicle seats off the bars",
    apply = apply, description = "The picture of a vehicle's seats, which shows while you ride one, sits beside the "
        .. "right-hand bars (move it with /auro unlock). Off: Blizzard's place, over those bars." }

for _, entry in ipairs({
    { type = "header", label = "Text" },
    { type = "toggle", key = "showHotkeys", label = "Show hotkeys", apply = apply,
      description = "The key bound to each button, in its corner." },
    { type = "toggle", key = "shortHotkeys", label = "Short hotkeys", apply = apply,
      description = "S1 for Shift-1, M4 for mouse button 4, and so on." },
    { type = "toggle", key = "showMacroNames", label = "Show macro names", apply = apply,
      description = "A macro's name along the bottom of its button." },
    { type = "select", key = "cooldownNumbers", label = "Cooldown numbers", choices = bars.COOLDOWN_NUMBERS,
      apply = apply,
      description = "Blizzard's setting is Options > Action Bars > Show numbers for cooldowns." },
    { type = "range", key = "hotkeySize", label = "Hotkey text size", min = LIMITS.hotkeySize[1],
      max = LIMITS.hotkeySize[2], step = 1, apply = apply, description = "The size of the hotkey text." },
    { type = "range", key = "countSize", label = "Count text size", min = LIMITS.countSize[1],
      max = LIMITS.countSize[2], step = 1, apply = apply,
      description = "The size of item and charge counts." },
    { type = "range", key = "nameSize", label = "Macro name size", min = LIMITS.nameSize[1],
      max = LIMITS.nameSize[2], step = 1, apply = apply, description = "The size of macro names." },
    { type = "range", key = "cooldownSize", label = "Cooldown number size", min = LIMITS.cooldownSize[1],
      max = LIMITS.cooldownSize[2], step = 1, apply = apply,
      description = "The size of the countdown on buttons." },

    { type = "header", label = "Size and layout" },
    { type = "note", label = "Moving bars", text = "Move bars with /auro unlock; a moved bar stays put. The Reset "
        .. "section below returns every bar to the AuroUI layout." },
    { type = "range", key = "buttonSize", label = "Shared button size", min = LIMITS.buttonSize[1],
      max = LIMITS.buttonSize[2], step = 1, apply = apply,
      disabled = blizzardShape, disabledReason = SHAPE_REASON,
      description = "Bars with Button size 0 use it." },
    { type = "range", key = "barSpacing", label = "Space between bars", min = LIMITS.barSpacing[1],
      max = LIMITS.barSpacing[2], step = 1, apply = apply,
      description = "Between the right-edge columns, and beside bar 1." },
    { type = "range", key = "rowSpacing", label = "Space between stacked rows", min = LIMITS.rowSpacing[1],
      max = LIMITS.rowSpacing[2], step = 1, apply = apply,
      description = "The gap between bars stacked above bar 1." },
    { type = "range", key = "bottomOffset", label = "Distance from the bottom edge", min = LIMITS.bottomOffset[1],
      max = LIMITS.bottomOffset[2], step = 1, apply = apply,
      description = "How far bar 1 sits above the bottom of the screen." },

    { type = "header", label = "Visibility" },
    { type = "note", label = "Fading note", text = "Each bar, the progress bars and the menus choose whether they "
        .. "fade in their own section. These timings apply to all of them." },
}) do settings[#settings + 1] = entry end
for _, spec in ipairs({
    { "fadeIn", "Fade in", 0, 2, "How long a faded bar takes to come back." },
    { "fadeOut", "Fade out", 0, 2, "How long a bar takes to fade." },
    { "fadeDelay", "Delay before fading out", 0, 5, "How long a bar waits once nothing needs it." },
}) do
    settings[#settings + 1] = { type = "range", key = spec[1], label = spec[2], min = spec[3], max = spec[4],
        step = 0.1, apply = apply, description = spec[5],
        format = function(value) return string.format("%.1f s", value) end }
end

for _, entry in ipairs({
    { type = "header", label = "Blizzard settings" },
    { type = "note", label = "Blizzard settings note", text = "Blizzard's own options, saved by the game. They can "
        .. "be changed while AuroBars is off." },
    { type = "toggle", label = "Press and hold casting", whenOff = true,
      description = "Blizzard's option (Options > Combat): holding a key repeats its spell.",
      get = function() return readHold() == true end, set = setHold,
      disabled = function() return readHold() == nil end,
      disabledReason = "This client has no press and hold casting." },
    { type = "toggle", label = "Free bag slots on the backpack", whenOff = true,
      description = "Blizzard's option: the backpack shows how many bag slots are free.",
      get = function() return bars:ReadFreeSlots() == true end, set = function(on) bars:SetFreeSlots(on) end,
      disabled = function() return bars:ReadFreeSlots() == nil end,
      disabledReason = "This client has no free bag slots option." },
}) do settings[#settings + 1] = entry end

-- Registration ---------------------------------------------------------------------------------

handle = engine:RegisterModule(addonName, {
    title = "Action Bars",
    minApi = 1,
    -- The settings shape. No older shape was released, so there is no migrate.
    version = 3,
    enabledByDefault = false,
    appearance = true,
    defaults = defaults,
    category = "Combat",
    command = "bars",
    description = "Blizzard's own buttons on AuroUI's bars, with press and hold casting.",
    settings = settings,
    readability = {
        compact = { buttonSize = 32, hotkeySize = 10, countSize = 11 },
        comfortable = { buttonSize = 40, hotkeySize = 11, countSize = 12 },
        summary = { compact = "buttons 32, hotkeys 10", comfortable = "buttons 40, hotkeys 11" },
    },
    about = "Blizzard's own buttons on AuroUI's bars: Blizzard's actions, paging, keybindings and press "
        .. "and hold casting, with AuroUI's layout. Turning this off gives Blizzard's bars back.",
    controls = {
        { label = function() return "Keybinds" end, action = openKeybind,
          opens = function() return bars.KeybindButton() end,
          -- The settings window steps aside (a restore bar brings it back).
          opened = function() engine:MinimiseOptions() end,
          description = "Blizzard's Quick Keybind mode: hover a button and press a key. Also /auro bars bind." },
    },
    selfTest = function(add) bars:SelfTest(add) end,
    setup = function(saved)
        repair(saved)
        seed(saved)
        db = saved
        bars.db, bars.handle = saved, handle
        bars:ComputeDefaults()
        for _, spec in ipairs(bars.SPECS) do
            local key = spec.key
            engine.Layout:Register(addonName, "bar" .. key, {
                label = spec.label,
                default = bars.defaults[key],
                get = function() return db.bars[key].position end,
                size = function()
                    local width, height = bars:Footprint(key)
                    return math.max(width, 20), math.max(height, 20)
                end,
                isActive = function() return bars:IsShownBar(key) end,
                apply = apply,
            })
        end
        for key, extra in pairs(bars.extras) do
            engine.Layout:Register(addonName, key, {
                label = extra.label,
                default = bars.defaults[key],
                get = function() return db[key].position end,
                size = function()
                    local width, height = extra.size()
                    return math.max(width, 20), math.max(height, 8)
                end,
                -- The holder's room around the menu's buttons, left out when a box fits around it.
                inset = extra.inset,
                isActive = function() return bars:IsShownBar(key) end,
                apply = apply,
            })
        end
    end,
    onEnable = function()
        handle:RegisterEvent("PLAYER_ENTERING_WORLD", apply)
        handle:RegisterEvent("UPDATE_SHAPESHIFT_FORMS", function() bars:Queue() end)
        -- The totem bar shows and hides with the player's totem slots.
        handle:RegisterEvent("UPDATE_MULTI_CAST_ACTIONBAR", function() bars:Queue() end)
        handle:RegisterEvent("UPDATE_BINDINGS", function() handle:WhenSafe("hotkeys", function() bars:ApplyHotkeys() end) end)
        -- Buttons created later (other addons, load-on-demand bars).
        handle:RegisterEvent("ADDON_LOADED", apply)
        -- Empty buttons and faded bars show fully while something is on the cursor.
        for _, event in ipairs({ "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID", "CURSOR_CHANGED" }) do
            handle:RegisterEvent(event, function()
                bars:RefreshEmpty()
                bars:RefreshFade()
            end)
        end
        for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED",
            "MODIFIER_STATE_CHANGED" }) do
            handle:RegisterEvent(event, function() bars:RefreshFade() end)
        end
        for _, event in ipairs(bars:StatusEvents()) do
            handle:RegisterEvent(event, function(name, ...) bars:OnStatusEvent(name, ...) end)
        end
        handle:RegisterEvent("ACTION_RANGE_CHECK_UPDATE", function(_, ...) bars:OnRangeEvent(...) end)
        bars:Apply(true)
    end,
    onDisable = function() bars:Apply(false) end,
    onProfile = function(saved)
        repair(saved)
        seed(saved)
        db = saved
        bars.db = saved
        bars:Apply()
    end,
    onCommand = onCommand,
})

-- The Aurochs theme's bull on empty buttons follows the suite's Appearance.
engine:On("AppearanceChanged", function(owner) if db and owner == nil then bars:RefreshEmpty() end end)

-- The layout editor names its entries "bar<key>".
engine:On("LayoutChanged", function(owner, entry)
    if owner == addonName and db then
        local key = type(entry) == "string" and (bars.extras[entry] and entry or entry:match("^bar(.+)$"))
        if key then bars:OnLayoutChanged(key) end
    end
end)
-- Edit Mode open: Blizzard's bars come back so it can move them.
engine:On("EditModeChanged", function()
    if bars.active then bars:Apply() end
end)
-- The layout editor shows faded bars fully.
engine:On("LayoutUnlocked", function() bars:RefreshFade() end)
-- The Info Panel showing progress bars or not: these step aside or come back.
engine:On("LayoutShared", function(name)
    if (name == "panelProgress" or name == "panelMenus") and bars.active then bars:Queue() end
end)
-- Another layout: Classic and Modern use Blizzard's bar shapes, Aurochs brings the player's back.
engine:On("LayoutPresetChanged", function()
    if bars.active then bars:Apply() end
end)

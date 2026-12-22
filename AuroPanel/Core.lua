-- AuroPanel: settings, repair, commands and module registration (/auro panel).
-- Readouts.lua has the readouts, Menus.lua the Addons and Menu readouts,
-- Opener.lua the secure click that opens Blizzard's windows, Feeds.lua other
-- addons' data feeds, Strips.lua the progress bars and Bar.lua the panel itself.
local addonName, panel = ...
local engine = AuroEngine
_G.AuroPanel = panel
panel.name = addonName
local db, handle

local LIMITS = { height = { 16, 40 }, fontSize = { 8, 16 }, edgePadding = { 0, 20 }, stripHeight = { 3, 16 } }

local EDGES = { { value = "TOP", label = "Top" }, { value = "BOTTOM", label = "Bottom" } }
local SIZING = { { value = "equal", label = "Equal" }, { value = "content", label = "Fit content" } }
local VALUE_COLORS = {
    { value = "accent", label = "Accent" }, { value = "class", label = "Class" }, { value = "white", label = "White" },
}
local CLOCKS = { { value = "local", label = "Local time" }, { value = "realm", label = "Realm time" } }
local STRIP_TEXT = {
    { value = "hover", label = "On mouseover" }, { value = "always", label = "Always" },
    { value = "never", label = "Never" },
}
local STRIP_FORMATS = {
    { value = "both", label = "1,234 / 5,000 (24.7%)" }, { value = "value", label = "1,234 / 5,000" },
    { value = "percent", label = "24.7%" }, { value = "remaining", label = "3,766 to go" },
}
local CHOICES = { edge = EDGES, sizing = SIZING, valueColor = VALUE_COLORS, clockSource = CLOCKS,
    stripText = STRIP_TEXT, stripFormat = STRIP_FORMATS }

local defaults = {
    -- The bar: the bottom edge, 24 high, as the Aurochs layout has it.
    edge = "BOTTOM", height = 24, fontSize = 12, labels = true, valueColor = "accent", sizing = "equal",
    clockSource = "local", clock24 = true, reserveSpace = true, edgePadding = 4,
    -- Aurochs layout: the Menu and Bags readouts stand in for Action Bars' micro
    -- menu and bag bar, which step aside (panelMenus).
    menusInPanel = true,
    -- Readouts.
    show = {
        location = true, xp = false, friends = true, guild = true, gold = true, bags = true, durability = true,
        ammo = true, shards = true, performance = true, clock = true, addons = false, menu = false,
    },
    feeds = {},
    -- Progress bars (Strips.lua): experience, reputation and honor (at the cap), 16 high, above
    -- the bar (Aurochs). While any is on, AuroBars' bars above the action bars step aside.
    stripXP = true, stripReputation = true, stripHonor = true, stripHeight = 16, stripText = "hover",
    stripFormat = "both", stripRested = true, stripQuestXP = true, stripTooltip = true, stripAutoWatch = false,
    honorMaxLevelOnly = true, stripClassColor = false,
}
panel.defaults = defaults

-- Repair ----------------------------------------------------------------------------------------

local function repair(saved)
    local fixed = {}
    for key, range in pairs(LIMITS) do
        local value = saved[key]
        if type(value) ~= "number" or value % 1 ~= 0 or value < range[1] or value > range[2] then
            saved[key] = defaults[key]
            fixed[#fixed + 1] = key
        end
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
    if type(saved.show) ~= "table" then
        saved.show = {}
        fixed[#fixed + 1] = "show"
    end
    for id, value in pairs(defaults.show) do
        if type(saved.show[id]) ~= "boolean" then
            saved.show[id] = value
            fixed[#fixed + 1] = "show." .. id
        end
    end
    if type(saved.feeds) ~= "table" then
        saved.feeds = {}
        fixed[#fixed + 1] = "feeds"
    end
    for name, value in pairs(saved.feeds) do
        if type(name) ~= "string" or value ~= true then saved.feeds[name] = nil end
    end
    if #fixed > 0 then
        engine.Log:Warn(addonName, "settings.repair", "Restored defaults for damaged settings: "
            .. table.concat(fixed, ", ") .. ".")
    end
    return fixed
end
panel.Repair = function(_, saved) return repair(saved) end

local function repairGold(global)
    if type(global.gold) ~= "table" then global.gold = {} end
    for name, entry in pairs(global.gold) do
        if type(name) ~= "string" or type(entry) ~= "table" or type(entry.copper) ~= "number" then
            global.gold[name] = nil
        end
    end
end

-- Commands --------------------------------------------------------------------------------------

local say = panel.Say

local function onCommand(rest)
    local command = rest:lower():match("^(%S*)") or ""
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
    elseif command == "feeds" then
        panel:ToggleFeedWindow()
    elseif command == "refresh" then
        if not panel.active then return say("turn AuroPanel on first.") end
        panel:ReadStrips()
        panel:Layout()
        say("refreshed.")
    else
        say("use /auro panel enable, disable, feeds or refresh.")
    end
end

-- Settings --------------------------------------------------------------------------------------

local function refresh() panel:Apply() end
local function strips() panel:ReadStrips(); panel:Layout() end

local function setting(entry)
    entry.apply = entry.apply or refresh
    return entry
end

-- The panel hosts the micro menu and bags: its switch, in the Aurochs layout.
function panel:MenusInPanel()
    return db ~= nil and db.menusInPanel == true and not engine.Layout:IsBlizzard()
end

local function stripOff(key)
    return function() return not db[key] end
end

local function noHonor() return type(UnitHonorMax) ~= "function" end

-- Sections follow the settings rules (dev/tests/menus.lua): General, Readouts, Progress bars, then Text.
local settings = {
    { type = "header", label = "General" },
    setting({ type = "select", key = "edge", label = "Screen edge", choices = EDGES,
      description = "Along the top or the bottom of the screen. Choosing a layout on the Layout page sets it." }),
    setting({ type = "range", key = "height", label = "Bar height", min = LIMITS.height[1], max = LIMITS.height[2],
      step = 1, description = "How tall the panel is." }),
    setting({ type = "toggle", key = "reserveSpace", label = "Reserve space for the bar",
      description = "Frames on that edge move clear of the bar, the minimap, buffs and objectives included; chat "
          .. "stays put. Waits for combat to end." }),
    setting({ type = "range", key = "edgePadding", label = "Gap beside the bar", min = LIMITS.edgePadding[1],
      max = LIMITS.edgePadding[2], step = 1, description = "Extra room between the panel and the frames moved clear of it.",
      disabled = stripOff("reserveSpace"), disabledReason = "Turn on Reserve space for the bar first." }),
    setting({ type = "toggle", key = "menusInPanel", label = "Micro menu and bags in the panel",
      description = "In the Aurochs layout, the Menu and Bags readouts take the place of Action Bars' micro menu "
          .. "and bag bar, which step aside. Blizzard Classic and Modern keep Blizzard's own." }),
    { type = "header", label = "Readouts" },
}

for _, spec in ipairs(panel.readouts) do
    local entry = setting({ type = "toggle", key = "show." .. spec.id, label = spec.label, description = spec.desc,
        hidden = spec.supported and function() return not panel:Supported(spec) end or nil })
    if spec.requested then
        entry.key, entry.apply = nil, nil
        entry.get = function() return (db and db.show[spec.id]) or spec.requested() or false end
        entry.set = function(value)
            db.show[spec.id] = value and true or false
            panel:Apply()
        end
        entry.disabled = spec.requested
        entry.disabledReason = spec.requestedReason or function()
            return "Shown because AuroMaps' Addon menu button is set to In the Info Panel."
        end
    end
    settings[#settings + 1] = entry
end

local more = {
    { type = "header", label = "Progress bars" },
    setting({ type = "toggle", key = "stripXP", label = "Experience", apply = strips,
      description = "A thin bar along the panel's inner edge, below the level cap. While any of these is on, "
          .. "the Info Panel shows the progress bars and Action Bars' own step aside. "
          .. "Aurochs only: Classic and Modern show Action Bars' progress bars in Blizzard's place." }),
    setting({ type = "toggle", key = "stripClassColor", label = "Class-colored experience", apply = strips,
      description = "The experience you have earned takes your class color instead of purple.",
      disabled = stripOff("stripXP"), disabledReason = "Turn on Experience first." }),
    setting({ type = "toggle", key = "stripRested", label = "Rested experience", apply = strips,
      description = "A lighter band for the rested bonus on the experience bar.",
      disabled = stripOff("stripXP"), disabledReason = "Turn on Experience first." }),
    setting({ type = "toggle", key = "stripQuestXP", label = "Quest experience", apply = strips,
      description = "A band for the experience waiting in quests you can turn in.",
      disabled = stripOff("stripXP"), disabledReason = "Turn on Experience first." }),
    setting({ type = "toggle", key = "stripReputation", label = "Reputation", apply = strips,
      description = "The faction chosen to show on the experience bar in the reputation window." }),
    setting({ type = "toggle", key = "stripAutoWatch", label = "Follow your latest reputation",
      description = "Switches the watched faction as you gain reputation.",
      apply = strips, disabled = stripOff("stripReputation"), disabledReason = "Turn on Reputation first." }),
    setting({ type = "toggle", key = "stripHonor", label = "Honor", apply = strips, hidden = noHonor,
      description = "Honor toward your next rank." }),
    setting({ type = "toggle", key = "honorMaxLevelOnly", label = "Honor only at the level cap", apply = strips,
      description = "The honor bar shows only once you reach the level cap.",
      hidden = noHonor, disabled = stripOff("stripHonor"), disabledReason = "Turn on Honor first." }),
    setting({ type = "select", key = "stripText", label = "Text", choices = STRIP_TEXT, apply = strips,
      description = "When the numbers show on the bars. Thin bars are hard to read: raise Bar height to read them." }),
    setting({ type = "select", key = "stripFormat", label = "Text format", choices = STRIP_FORMATS,
      apply = strips, description = "Current and maximum, percent, or what is left." }),
    setting({ type = "range", key = "stripHeight", label = "Bar height", min = LIMITS.stripHeight[1],
      max = LIMITS.stripHeight[2], step = 1, description = "How thick each progress bar is." }),
    setting({ type = "toggle", key = "stripTooltip", label = "Tooltips", apply = strips,
      description = "Hovering a bar shows its full numbers, rested experience and the quests ready to hand in." }),
    { type = "header", label = "Text" },
    setting({ type = "range", key = "fontSize", label = "Font size", min = LIMITS.fontSize[1],
      max = LIMITS.fontSize[2], step = 1,
      description = "The size of the readouts' letters." }),
    setting({ type = "toggle", key = "labels", label = "Show labels", description = "Gold: 12g 4s, or only 12g 4s." }),
    setting({ type = "select", key = "sizing", label = "Readout widths", choices = SIZING,
      description = "Fit content gives long readouts more room; equal keeps evenly spaced columns." }),
    setting({ type = "select", key = "valueColor", label = "Value color", choices = VALUE_COLORS,
      description = "Warnings such as low durability or high latency always use green, yellow and red." }),
    setting({ type = "select", key = "clockSource", label = "Clock", choices = CLOCKS,
      description = "The clock readout shows your computer's time or the realm's." }),
    setting({ type = "toggle", key = "clock24", label = "24-hour clock",
      description = "15:30 instead of 3:30 PM." }),
}
for _, entry in ipairs(more) do settings[#settings + 1] = entry end

-- Module ----------------------------------------------------------------------------------------

local function whenActive(fn)
    return function(...) if panel.active then fn(...) end end
end

-- One handler per event: the readouts that read it, and the strips.
local function events()
    local map = {}
    local function add(event, fn)
        map[event] = map[event] or {}
        table.insert(map[event], fn)
    end
    for _, spec in ipairs(panel.readouts) do
        for _, event in ipairs(spec.events or {}) do
            add(event, function() panel:Refresh(spec.id) end)
        end
    end
    for _, event in ipairs(panel.StripEvents()) do
        add(event, function(...) panel:OnStripEvent(...) end)
    end
    add("PLAYER_MONEY", function() panel:TrackGold() end)
    add("PLAYER_ENTERING_WORLD", function()
        panel:TrackGold()
        panel:Refresh()
    end)
    -- The compartment and LibDataBroker can arrive with a later addon.
    add("ADDON_LOADED", function()
        panel:HookCompartment()
        panel:HookBroker()
    end)
    -- Ammo and soul shards apply by class and gear; the readout set can change.
    add("PLAYER_EQUIPMENT_CHANGED", function() handle:Coalesce("supported", function() panel:Layout() end, 0.2) end)
    return map
end

-- Engine events outlive the module; they act only while it is on.
engine:On("LayoutShared", function(name)
    if panel.active and name == "minimapAddons" then panel:Layout() end
end)
engine:On("EditModeChanged", function()
    if panel.active then panel:Layout() end
end)
-- A layout puts the panel on its edge: the top in Classic and Modern, where
-- Blizzard's action bars hold the bottom, the bottom in Aurochs. Classic and
-- Modern also turn the progress bars off (AuroBars' take over in Blizzard's place).
engine:On("LayoutPresetChanged", function(name)
    if db then db.edge = engine.Layout:IsBlizzard(name) and "TOP" or "BOTTOM" end
    if panel.active then
        panel:ReadStrips()
        panel:Apply()
    end
end)
engine.Skin:OnChange(function()
    if panel.active then panel:Refresh() end
end)

handle = engine:RegisterModule(addonName, {
    title = "Info Panel",
    minApi = 1,
    version = 1,
    enabledByDefault = false,
    appearance = true,
    defaults = defaults,
    globalDefaults = { gold = {} },
    category = "Interface",
    command = "panel",
    description = "Zone, friends, guild, gold, bags, durability, performance, time and addon data feeds.",
    settings = settings,
    readability = {
        compact = { fontSize = 11 }, comfortable = { fontSize = 12 },
        summary = { compact = "text 11", comfortable = "text 12" },
    },
    conflicts = { "ElvUI", "Titan", "ChocolateBar" },
    about = "An information bar along the top or bottom of the screen: zone, friends, guild, gold, bags, "
        .. "durability, performance, time and other addons' data feeds.",
    controls = {
        { label = function() return "Data feeds" end, action = function() panel:ToggleFeedWindow() end,
          description = "Choose which of other addons' LibDataBroker feeds show on the panel. Also /auro panel feeds." },
    },
    selfTest = function(add)
        if not panel.frame then return add("fail", "The information bar was not built.") end
        local n = 0
        for _ in pairs(panel.feeds or {}) do n = n + 1 end
        add("pass", string.format("The information bar is built with %d data feeds.", n))
    end,
    setup = function(saved, store)
        repair(saved)
        repairGold(store.global)
        db = saved
        panel.db, panel.store, panel.handle = saved, store, handle
    end,
    onEnable = function()
        for event, list in pairs(events()) do
            handle:RegisterEvent(event, whenActive(function(...)
                for _, fn in ipairs(list) do fn(...) end
            end))
        end
        panel:Apply(true)
    end,
    onDisable = function() panel:Apply(false) end,
    onProfile = function(saved)
        repair(saved)
        db = saved
        panel.db = saved
        panel:Apply()
    end,
    onCommand = onCommand,
})

-- AuroMaps: settings, repair, commands and module registration (/auro maps).
-- Map.lua styles and places the map, Info.lua adds the zone text,
-- coordinates and difficulty badge, Extras.lua the click menus, flat
-- icons, mail and clock, Compartment.lua the addon menu button,
-- Buttons.lua the addon button drawer and Header.lua the strip above the
-- map that holds the zone text and icons.
local addonName, maps = ...
local engine = AuroEngine
_G.AuroMaps = maps
maps.name = addonName
local db, handle

local LIMITS = { size = maps.SIZE, zoneSize = { 8, 18 }, autoZoom = { 0, 60 }, drawerColumns = { 1, 12 } }

local CLOCK_MODES = {
    { value = "auto", label = "Automatic" }, { value = "show", label = "Show" }, { value = "hide", label = "Hide" },
}
local ADDON_BUTTON = {
    { value = "show", label = "On the minimap" }, { value = "hide", label = "Hidden" },
    { value = "panel", label = "In the Info Panel" },
}
local PRECISION = {
    { value = 0, label = "None (45, 62)" }, { value = 1, label = "One (45.3, 62.1)" },
    { value = 2, label = "Two (45.31, 62.08)" },
}
local HEADER_SIDES = { { value = "top", label = "Above the map" }, { value = "bottom", label = "Below the map" } }
local CHOICES = { clockMode = CLOCK_MODES, addonButton = ADDON_BUTTON, coordsPrecision = PRECISION,
    headerSide = HEADER_SIDES }

local function copyPosition(position)
    return { point = position.point, relPoint = position.relPoint, x = position.x, y = position.y }
end

local defaults = {
    -- The map.
    managePosition = true, position = copyPosition(maps.DEFAULT_POSITION),
    square = true, border = true, customSize = false, size = 180,
    hideZoom = true, hideArt = true, questAreas = true, questRing = true, autoZoom = 10,
    -- The header strip above (or below) the map holds the zone text, coordinates and icons.
    headerStrip = true, headerSide = "top", buttonsOnHover = false,
    -- Text.
    zoneText = true, zoneSize = 12, coords = true, coordsPrecision = 1, difficulty = true,
    -- Buttons and clicks.
    flatTracking = true, flatCalendar = true, clickActions = true, flatMail = true, queueCorner = true, hideDiel = true,
    clockMode = "auto", addonButton = "show",
    -- The drawer: LibDBIcon buttons; other addons' only when asked (question 2).
    collectButtons = true, collectOther = false, flatButtons = true, drawerColumns = 6,
    -- Other addons' buttons left on the square map sit on its edge.
    alignOther = true,
}
maps.defaults = defaults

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
    if not engine.Layout:IsValidPosition(saved.position) then
        saved.position = copyPosition(maps.DEFAULT_POSITION)
        fixed[#fixed + 1] = "position"
    end
    if #fixed > 0 then
        engine.Log:Warn(addonName, "settings.repair", "Restored defaults for damaged settings: "
            .. table.concat(fixed, ", ") .. ".")
    end
    return fixed
end
maps.Repair = function(_, saved) return repair(saved) end

-- Applying --------------------------------------------------------------------------------------

-- shown: the module is on (onEnable and onDisable pass it; the handle still
-- reads as on while it turns off).
function maps:Apply(shown)
    if not db then return end
    if shown == nil then shown = handle:IsEnabled() end
    self.active = shown and maps.Map() ~= nil or false
    self:ApplyMap(db)
    self:ApplyHeader(db)
    self:ApplyInfo(db)
    self:ApplyExtras(db)
    self:ApplyCompartment(db)
    self:ApplyButtons(db)
    self:ApplyHover()
    self:ApplyPosition()
    self:PublishEdge()
end

local function refresh() maps:Apply() end

-- Commands --------------------------------------------------------------------------------------

local function say(text) print("AuroMaps: " .. text) end

local function collect()
    if not maps.active then return say("turn AuroMaps on first.") end
    if maps.yieldTo then return say(maps.yieldTo .. " collects the addon buttons; AuroMaps leaves them to it.") end
    if not db.collectButtons then return say("turn on Gather buttons in a drawer first.") end
    local added = maps:CollectButtons()
    say(added == 1 and "collected 1 new button." or ("collected " .. added .. " new buttons."))
end

local function onCommand(rest)
    local command = rest:lower():match("^(%S*)") or ""
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
    elseif command == "collect" then
        collect()
    elseif command == "coords" then
        if not maps.active then return say("turn AuroMaps on first.") end
        if handle:Report(engine:SetOption(addonName, "coords", not db.coords)) then
            say("coordinates " .. (db.coords and "on." or "off."))
        end
    elseif command == "reset" then
        if handle:Report(engine.Layout:Reset(addonName)) then say("position reset.") end
    else
        say("use /auro maps enable, disable, collect, coords or reset.")
    end
end

-- Settings --------------------------------------------------------------------------------------

local function setting(entry)
    entry.apply, entry.safe = refresh, true
    return entry
end

local function collectorNote()
    local collector = maps.ButtonCollector()
    if collector then return collector .. " collects the addon buttons; AuroMaps leaves them to it." end
end

-- Sections follow the settings rules (dev/tests/menus.lua): General, the map's own parts, then Text and
-- Blizzard settings.
local settings = {
    { type = "header", label = "General" },
    setting({ type = "toggle", key = "managePosition", label = "Place the minimap",
      description = "Move the map with /auro unlock; Edit Mode moves Blizzard's own position while it is open. "
          .. "Off hands the position back to Blizzard and Edit Mode." }),
    setting({ type = "toggle", key = "square", label = "Square map",
      description = "Also tells minimap button libraries the map is square, so their buttons follow its edge." }),
    setting({ type = "toggle", key = "border", label = "1px border",
      description = "A thin dark line around the square map.",
      disabled = function() return not db.square end, disabledReason = "Turn on Square map first." }),
    setting({ type = "toggle", key = "hideArt", label = "Hide the compass ring",
      description = "Blizzard's round border and its compass letters." }),
    setting({ type = "toggle", key = "customSize", label = "Custom map size",
      description = "Off keeps the size Edit Mode gives the map." }),
    setting({ type = "range", key = "size", label = "Map size", min = LIMITS.size[1], max = LIMITS.size[2], step = 2,
      description = "The map's width and height.",
      disabled = function() return not db.customSize end,
      disabledReason = "Turn on Custom map size first." }),
    setting({ type = "toggle", key = "hideZoom", label = "Hide the zoom buttons",
      description = "The mouse wheel zooms the map." }),
    setting({ type = "range", key = "autoZoom", label = "Zoom out after (seconds)",
      min = LIMITS.autoZoom[1], max = LIMITS.autoZoom[2], step = 1,
      description = "After you zoom in, the map zooms back out on its own after this long. 0 keeps the zoom." }),
    setting({ type = "toggle", key = "questAreas", label = "Shade quest areas",
      description = "Blizzard's shaded areas around quest and bonus objective targets. Off leaves only the markers." }),
    setting({ type = "toggle", key = "questRing", label = "Quest area ring",
      description = "A pale square ring just inside the map's edge while you stand in a quest's area. The round map "
          .. "has Blizzard's own.",
      disabled = function() return not db.square end, disabledReason = "Turn on Square map first." }),
    -- Blizzard's own setting (a character CVar), usable while AuroMaps is off.
    { type = "toggle", label = "Rotate the map", whenOff = true,
      description = "Blizzard's setting: the map turns with you and north moves around the edge; off keeps north up.",
      get = function() return type(GetCVarBool) == "function" and GetCVarBool("rotateMinimap") or false end,
      set = function(value) if type(SetCVar) == "function" then SetCVar("rotateMinimap", value and "1" or "0") end end },
    { type = "header", label = "Buttons" },
    setting({ type = "toggle", key = "headerStrip", label = "Header strip",
      description = "The zone text, coordinates and icons sit on a thin dark strip along the map, so map pins "
          .. "from quest addons never cover them. Off puts them inside the map's edges." }),
    setting({ type = "select", key = "headerSide", label = "Header strip position", choices = HEADER_SIDES,
      description = "Above or below the map.",
      disabled = function() return not db.headerStrip end, disabledReason = "Turn on Header strip first." }),
    setting({ type = "toggle", key = "buttonsOnHover", label = "Show buttons on mouseover",
      description = "The tracking, calendar, addon menu and drawer icons stay hidden until the pointer is over "
          .. "the map or the header strip. The zone text, coordinates and difficulty badge always show." }),
    setting({ type = "toggle", key = "flatTracking", label = "Flat tracking icon",
      description = "Blizzard's tracking button becomes a flat icon on the left of the header strip." }),
    setting({ type = "toggle", key = "flatCalendar", label = "Flat calendar icon",
      description = "Blizzard's calendar button becomes a flat icon on the left of the header strip." }),
    setting({ type = "toggle", key = "clickActions", label = "Right and middle click menus",
      description = "Clicks on the map open the tracking menu or the calendar. Ignored in combat. Any click still "
          .. "pings." }),
    setting({ type = "toggle", key = "flatMail", label = "Mail icon in the corner",
      description = "Blizzard's new-mail indicator becomes a flat icon in the map's corner." }),
    setting({ type = "toggle", key = "queueCorner", label = "Group finder eye in the corner",
      description = "While you queue, Blizzard's green eye is icon-sized in the map's bottom left corner. "
          .. "Off: Blizzard's size and place." }),
    setting({ type = "toggle", key = "hideDiel", label = "Hide the day/night badge",
      description = "Removes the sun and moon badge from the map's edge." }),
    setting({ type = "select", key = "clockMode", label = "Minimap clock", choices = CLOCK_MODES,
      description = "Automatic hides the clock while AuroPanel shows the time." }),
    setting({ type = "select", key = "addonButton", label = "Addon menu button", choices = ADDON_BUTTON,
      description = "Blizzard's addon menu button, flat on the right of the header strip. Hidden: AuroUI stays on "
          .. "its minimap button or in the drawer. In the Info Panel: its list opens from the panel's Addons "
          .. "readout; the button stays on the map while the panel is off." }),
    { type = "header", label = "Addon buttons" },
    setting({ type = "toggle", key = "collectButtons", label = "Gather buttons in a drawer",
      disabled = function() return collectorNote() ~= nil end,
      disabledReason = function() return collectorNote() end,
      description = "LibDBIcon minimap buttons gather behind one small button. Escape closes the drawer. Turning "
          .. "this off puts them back on the map." }),
    setting({ type = "toggle", key = "collectOther", label = "Also gather other buttons",
      disabled = function() return not db.collectButtons end,
      disabledReason = "Turn on Gather buttons in a drawer first.",
      description = "Buttons that do not use LibDBIcon, found by name and size. Map pins from quest, gathering and "
          .. "waypoint addons are skipped." }),
    setting({ type = "toggle", key = "flatButtons", label = "Flat square button icons",
      description = "Collected buttons lose their round border and line up as flat squares.",
      disabled = function() return not db.collectButtons end,
      disabledReason = "Turn on Gather buttons in a drawer first." }),
    setting({ type = "toggle", key = "alignOther", label = "Align other buttons to the edge",
      description = "Addon buttons left on the map, placed for a round map, move out to the square map's edge. "
          .. "Turning this off puts them back where their addon placed them.",
      disabled = function() return not db.square end, disabledReason = "Turn on Square map first." }),
    setting({ type = "range", key = "drawerColumns", label = "Drawer columns", min = LIMITS.drawerColumns[1],
      max = LIMITS.drawerColumns[2], step = 1, advanced = true,
      disabled = function() return not db.collectButtons end,
      disabledReason = "Turn on Gather buttons in a drawer first." }),
    { type = "button", label = "Collect new buttons",
      description = "Gathers buttons addons made after login.", action = collect,
      disabled = function() return not db.collectButtons or collectorNote() ~= nil end,
      disabledReason = "Turn on Gather buttons in a drawer first." },
    { type = "header", label = "Text" },
    setting({ type = "toggle", key = "zoneText", label = "Zone text",
      description = "On the header strip (or inside the map's top edge), colored by PvP status. Click it to open "
          .. "the world map." }),
    setting({ type = "range", key = "zoneSize", label = "Zone text size", min = LIMITS.zoneSize[1],
      max = LIMITS.zoneSize[2], step = 1, description = "The size of the zone name's letters." }),
    setting({ type = "toggle", key = "coords", label = "Player coordinates",
      description = "A second line on the header strip under the zone text (or inside the map's bottom edge), in "
          .. "place of the client's own. With the header strip on, the client's own always make way. Hidden where "
          .. "the client reports no map position. /auro maps coords toggles them." }),
    setting({ type = "select", key = "coordsPrecision", label = "Coordinate decimals", choices = PRECISION,
      description = "How many decimal places the coordinates show.",
      disabled = function() return not db.coords end, disabledReason = "Turn on Player coordinates first." }),
    setting({ type = "toggle", key = "difficulty", label = "Instance difficulty",
      description = "A small badge such as 5, 25H or 40 inside instances." }),
}

-- Module ----------------------------------------------------------------------------------------

local function whenActive(fn)
    return function(...) if maps.active then fn(...) end end
end

local function updateZone() maps:UpdateZone() end
local function updateDifficulty() maps:UpdateDifficulty() end

-- Engine events outlive the module; they act only while it is on.
engine:On("LayoutShared", function(name)
    if not maps.active or (name ~= "panelClock" and name ~= "panelAddons") then return end
    handle:WhenSafe("shared", function()
        maps:ApplyExtras(db)
        maps:ApplyCompartment(db)
    end)
end)
engine:On("EditModeChanged", function()
    if maps.active then handle:WhenSafe("editMode", function() maps:ApplyPosition() end) end
end)

handle = engine:RegisterModule(addonName, {
    title = "Minimap",
    minApi = 1,
    -- 2: coordinates on by default; they live on the header strip.
    version = 2,
    -- Before 2, coordinates off still left Blizzard's own on screen; the
    -- header strip makes way for those, so its own line takes over.
    migrate = function(saved, from)
        if from < 2 then saved.coords = true end
    end,
    enabledByDefault = false,
    -- The page ends with Appearance: follow the suite or use a custom look.
    appearance = true,
    secure = true,
    defaults = defaults,
    category = "Interface",
    command = "maps",
    description = "A square, flat map with tidy addon buttons, zone text, coordinates and click menus.",
    settings = settings,
    conflicts = { "ElvUI", "SexyMap", "BasicMinimap", "Chinchilla", "ForeverMinimap" },
    about = "A square, flat minimap with tidy addon buttons. Turning this off gives Blizzard's minimap back.",
    selfTest = function(add)
        if not maps.Map() then return add("fail", "Blizzard's minimap was not found.") end
        local width, height = maps:MapSize()
        add("pass", string.format("The minimap is %d by %d.", math.floor(width + 0.5), math.floor(height + 0.5)))
        if maps.yieldTo then
            add("warn", "Another addon collects the minimap buttons, so AuroUI leaves them alone.")
        end
    end,
    setup = function(saved)
        repair(saved)
        db = saved
        maps.db, maps.handle = saved, handle
        engine.Layout:Register(addonName, "map", {
            label = "Minimap",
            -- Blizzard Classic and Modern: the same top right corner as Aurochs.
            default = {
                aurochs = maps.DEFAULT_POSITION,
                classic = maps.DEFAULT_POSITION,
                modern = maps.DEFAULT_POSITION,
            },
            get = function() return db.position end,
            size = function() return maps:MapSize() end,
            isActive = function() return maps:IsPlacing() end,
            apply = function() handle:WhenSafe("position", function() maps:QueuePosition() end) end,
        })
    end,
    onEnable = function()
        for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
            handle:RegisterEvent(event, whenActive(updateZone))
        end
        for _, event in ipairs({ "PLAYER_DIFFICULTY_CHANGED", "UPDATE_INSTANCE_INFO", "GROUP_ROSTER_UPDATE" }) do
            handle:RegisterEvent(event, whenActive(updateDifficulty))
        end
        for _, event in ipairs({ "PLAYER_INSIDE_QUEST_BLOB_STATE_CHANGED", "QUEST_LOG_UPDATE" }) do
            handle:RegisterEvent(event, whenActive(function() maps:QueueQuestRing() end))
        end
        handle:RegisterEvent("PLAYER_ENTERING_WORLD", whenActive(function()
            maps:UpdateZone()
            maps:QueueQuestRing()
            maps:UpdateDifficulty()
            maps:ScheduleCoords()
            -- Loading screens and cutscenes can reset the size (SexyMap #366).
            handle:WhenSafe("size", function() maps:ApplySize(db) end)
            maps:QueuePosition()
        end))
        handle:RegisterEvent("CINEMATIC_STOP", whenActive(function()
            handle:WhenSafe("size", function() maps:ApplySize(db) end)
        end))
        for _, event in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
            handle:RegisterEvent(event, whenActive(function() maps:AlignOtherButtons() end))
        end
        handle:RegisterEvent("ADDON_LOADED", whenActive(function(_, name)
            if name == "Blizzard_HybridMinimap" then maps:ApplyHybrid() end
            -- The clock loads on demand; a collector may arrive late.
            handle:Coalesce("addonLoaded", function()
                handle:WhenSafe("addonLoaded", function()
                    maps:ApplyExtras(db)
                    maps:ApplyButtons(db)
                end)
            end, 0.2)
        end))
        maps:Apply(true)
    end,
    onDisable = function() maps:Apply(false) end,
    onProfile = function(saved)
        repair(saved)
        db = saved
        maps.db = saved
        maps:Apply()
    end,
    onCommand = onCommand,
})

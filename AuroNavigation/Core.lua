-- AuroNavigation: settings, repair, the update loop, events, commands and
-- module registration (/auro nav, /anav, /way). A TomTom replacement with
-- AuroUI's arrow and FarstriderLib's routes when it is installed.
local addonName, nav = ...
local engine = AuroEngine
local Route, Commands = nav.Route, nav.Commands
local handle

local ARROW_TICK, DISTANCE_TICK, ROUTE_TICK = 0.05, 0.2, 0.25
local RANGES = { arrivalDistance = { 1, 100 }, clearDistance = { 0, 100 }, arrowScale = { 0.5, 2 } }
local defaults = {
    showArrow = true, arrowScale = 1, ring = true, showDistance = true, showTitle = true, showHint = true,
    showTime = true, arrivalDistance = 15, clearDistance = 10, arrivalSound = false,
    autoArrow = true, nextClosest = true, persistent = true, announce = true,
    worldPins = true, minimapPins = true, corpseArrow = true, questArrow = true, followMenu = true, worldClick = true, shareReceive = true, routes = true, routeLine = true, minimapLine = true, metric = false,
    -- At the very top, clear of Blizzard's zone text (TOP -128) and the bosses below.
    arrowPosition = { point = "TOP", relPoint = "TOP", x = 0, y = -4 },
}
-- Where the arrow sat before 0.2.0: an untouched one moves to the new default.
local OLD_ARROW_Y = -150

local function repair(saved)
    local fixed = {}
    for key, value in pairs(defaults) do
        if type(value) == "boolean" and type(saved[key]) ~= "boolean" then
            saved[key] = value
            fixed[#fixed + 1] = key
        end
    end
    for key, range in pairs(RANGES) do
        local value = saved[key]
        if type(value) ~= "number" or value ~= value or value < range[1] or value > range[2] then
            saved[key] = defaults[key]
            fixed[#fixed + 1] = key
        end
    end
    local spot = saved.arrowPosition
    if type(spot) ~= "table" then
        saved.arrowPosition = { point = "TOP", relPoint = "TOP", x = 0, y = defaults.arrowPosition.y }
        fixed[#fixed + 1] = "arrowPosition"
    elseif spot.point == "TOP" and spot.relPoint == "TOP" and spot.x == 0 and spot.y == OLD_ARROW_Y then
        spot.y = defaults.arrowPosition.y
    end
    if #fixed > 0 then
        engine.Log:Warn(addonName, "settings.repair", "Restored defaults for damaged settings: "
            .. table.concat(fixed, ", ") .. ".")
    end
    return fixed
end

local function repairSaved(saved)
    if type(saved.waypoints) ~= "table" then saved.waypoints = {} end
    local kept = {}
    for _, entry in ipairs(saved.waypoints) do
        if type(entry) == "table" and type(entry[1]) == "number" and type(entry[2]) == "number"
            and type(entry[3]) == "number" then
            kept[#kept + 1] = entry
        end
    end
    saved.waypoints = kept
end

-- The update loop ---------------------------------------------------------------------------------

local updater = CreateFrame("Frame")
updater:Hide()
local clocks = { arrow = 0, distance = 0, route = 0 }
updater:SetScript("OnUpdate", function(_, elapsed)
    local now = GetTime()
    clocks.arrow, clocks.distance, clocks.route = clocks.arrow + elapsed, clocks.distance + elapsed,
        clocks.route + elapsed
    if clocks.route >= ROUTE_TICK then
        clocks.route = 0
        nav:UpdateRoute(now)
        nav:TickWorldMap()
    end
    if clocks.distance >= DISTANCE_TICK then
        clocks.distance = 0
        nav:CheckDistances()
        nav:CheckCorpse(now)
        nav:CheckQuest(now)
        nav:CheckFollow()
        nav:UpdateFeeds()
    end
    if clocks.arrow >= ARROW_TICK then
        nav:UpdateArrow(clocks.arrow, now)
        clocks.arrow = 0
    end
end)
nav.updater = updater

local function changed()
    nav:SyncProfile()
    nav:PlaceArrow()
    nav:Changed()
end

-- Settings --------------------------------------------------------------------------------------

local function setting(entry)
    entry.apply, entry.safe = changed, true
    return entry
end
local function arrowOff() return nav.db and not nav.db.showArrow end
local function routesOff() return nav.db and not nav.db.routes end

local settings = {
    { type = "header", label = "General" },
    setting({ type = "toggle", key = "showArrow", label = "Show the arrow",
      description = "The arrow points to the waypoint, or to the next step of the route. It hides in "
          .. "battlegrounds and comes back when you leave." }),
    setting({ type = "range", key = "arrowScale", label = "Arrow size", min = 0.5, max = 2, step = 0.05,
      format = function(value) return math.floor(value * 100 + 0.5) .. "%" end, disabled = arrowOff,
      disabledReason = "Turn on Show the arrow first.",
      description = "The arrow and its text, together." }),
    setting({ type = "toggle", key = "ring", label = "Ring", disabled = arrowOff,
      disabledReason = "Turn on Show the arrow first.", description = "A thin ring round the arrow." }),
    setting({ type = "toggle", key = "showDistance", label = "Distance", disabled = arrowOff,
      disabledReason = "Turn on Show the arrow first.",
      description = "How far the waypoint is, under the arrow." }),
    setting({ type = "toggle", key = "showTitle", label = "Waypoint name", disabled = arrowOff,
      disabledReason = "Turn on Show the arrow first.",
      description = "The waypoint's name, under the arrow." }),
    setting({ type = "toggle", key = "showHint", label = "Travel hint", disabled = arrowOff,
      disabledReason = "Turn on Show the arrow first.",
      description = "The route's next step, such as a flight path or your hearthstone." }),
    setting({ type = "toggle", key = "showTime", label = "Time to arrive", disabled = arrowOff,
      disabledReason = "Turn on Show the arrow first.",
      description = "How long it takes at the speed you are closing in." }),
    setting({ type = "toggle", key = "metric", label = "Metres", description = "Distances in metres, not yards." }),
    { type = "header", label = "Waypoints" },
    setting({ type = "range", key = "arrivalDistance", label = "Arrival distance", min = 1, max = 100, step = 1,
      format = function(value) return value .. " yd" end,
      description = "How near counts as arrived: the arrow shows a pin." }),
    setting({ type = "range", key = "clearDistance", label = "Remove on arrival", min = 0, max = 100, step = 1,
      format = function(value) return value == 0 and "Never" or (value .. " yd") end,
      description = "Waypoints you walk this near are removed. Applies to new waypoints." }),
    setting({ type = "toggle", key = "arrivalSound", label = "Sound on arrival",
      description = "A ping when you reach the arrow's waypoint." }),
    setting({ type = "toggle", key = "autoArrow", label = "Point to new waypoints",
      description = "A new waypoint takes the arrow, as TomTom does." }),
    setting({ type = "toggle", key = "nextClosest", label = "Then the closest",
      description = "When the arrow's waypoint goes, the arrow points to the closest one left." }),
    setting({ type = "toggle", key = "persistent", label = "Keep waypoints after logging out",
      description = "Applies to new waypoints. Addons may choose for their own." }),
    setting({ type = "toggle", key = "announce", label = "Say new waypoints in chat",
      description = "A chat line with the place of each waypoint you or an addon adds." }),
    setting({ type = "toggle", key = "worldPins", label = "World map pins",
      description = "A pin on the world map for each waypoint. Click it to point the arrow there; right-click "
          .. "removes or sends it." }),
    setting({ type = "toggle", key = "minimapPins", label = "Minimap pins",
      description = "A pin on the minimap for each waypoint, or a dot on the edge when it is further away." }),
    setting({ type = "toggle", key = "worldClick", label = "Ctrl+right-click the world map",
      description = "Ctrl+right-click on the world map adds a waypoint there." }),
    setting({ type = "toggle", key = "corpseArrow", label = "Point to your corpse",
      description = "When you release, the arrow points to your corpse until you are alive again." }),
    setting({ type = "toggle", key = "questArrow", label = "Point to your quest",
      description = "The arrow points to the quest you focus in the quest tracker, or else the closest quest "
          .. "you track, using the game's own quest markers. A waypoint you set keeps the arrow." }),
    setting({ type = "toggle", key = "followMenu", label = "Navigate to group members",
      description = "Adds Navigate to to a party or raid member's right-click menu: the arrow follows them "
          .. "as they move. Also /auro nav <name>, and a key binding for your target (Key Bindings, AddOns). "
          .. "The game hides their position inside dungeons and raids." }),
    setting({ type = "toggle", key = "shareReceive", label = "Accept shared waypoints",
      description = "Add waypoints that group or guild members send, from AuroNavigation or TomTom. "
          .. "Right-click a pin or the arrow to send one." }),
    { type = "header", label = "Routes" },
    { type = "note", label = "Routes note", text = function() return Route.StatusText() end },
    setting({ type = "toggle", key = "routes", label = "Use routes",
      description = "Point along FarstriderLib's route, with its travel hints." }),
    setting({ type = "toggle", key = "routeLine", label = "Route line on the world map", disabled = routesOff,
      disabledReason = "Turn on Use routes first.",
      description = "Draws the route from you to the waypoint on the world map." }),
    setting({ type = "toggle", key = "minimapLine", label = "Route line on the minimap", disabled = routesOff,
      disabledReason = "Turn on Use routes first.",
      description = "Draws the route on the minimap, up to its edge." }),
}

-- Commands --------------------------------------------------------------------------------------

local function onCommand(rest)
    local word, argument = rest:match("^(%S*)%s*(.-)$")
    word = (word or ""):lower()
    if word == "enable" or word == "disable" then
        handle:SetEnabled(word == "enable")
    elseif word == "" or word == "list" then
        Commands.Way("list")
    elseif word == "reset" or word == "clear" then
        Commands.Way("reset " .. argument)
    elseif word == "closest" then
        Commands.Closest()
    elseif word == "back" then
        Commands.Back()
    elseif word == "way" then
        Commands.Way(argument)
    elseif word == "stop" then
        if nav.follow then nav:StopFollow("the arrow stops following.") else handle:Say("not following anyone.") end
    elseif not nav.active then
        handle:Say("turn AuroNavigation on first: /auro enable nav.")
    elseif #nav.Follow.Units() > 0 then
        -- /auro nav <name> or /auro nav target: follow a group member.
        nav.Follow.Command(rest)
    else
        handle:Say("use /auro nav [list], way <zone x y>, closest, back, reset [all | zone], <group member>, "
            .. "target, stop, enable or disable.")
    end
end

handle = engine:RegisterModule(addonName, {
    title = "Navigation",
    minApi = 1,
    version = 1,
    enabledByDefault = false,
    defaults = defaults,
    charDefaults = { waypoints = {} },
    category = "Tools",
    command = "nav",
    conflicts = { "TomTom" },
    description = "Waypoints with an arrow, map pins and routes; answers addons that use TomTom.",
    settings = settings,
    about = "Sets waypoints with /way or from other addons (anything that supports TomTom), points an arrow at "
        .. "them and pins them on the maps. With FarstriderLib installed the arrow follows the route, with "
        .. "hints such as which flight path or your hearthstone to use.",
    selfTest = function(add)
        if nav.ownsTomTom then add("pass", "Addons that use TomTom reach AuroNavigation.")
        else add("warn", "The TomTom name belongs to another addon; AuroNavigation does not answer it.") end
        Route.Report(add)
    end,
    setup = function(saved, store)
        repair(saved)
        repairSaved(store.char)
        nav.db, nav.saved, nav.handle = saved, store.char, handle
        nav:BuildArrow()
        nav:BuildPins()
        engine.Layout:Register(addonName, "arrow", {
            label = "Navigation arrow",
            default = defaults.arrowPosition,
            get = function() return nav.db.arrowPosition end,
            size = function() return 190, 110 end,
            isActive = function() return nav.active == true and nav.db.showArrow end,
            apply = function() nav:PlaceArrow() end,
        })
        Commands.Register()
    end,
    onEnable = function()
        nav.active = true
        nav:InstallTomTom()
        nav:PlaceArrow()
        Route.Watch()
        nav:Restore()
        for _, event in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
            "PLAYER_ENTERING_WORLD" }) do
            handle:RegisterEvent(event, function() nav.rebuilt = true; nav.corpseRetry = nil; nav.questDirty = true end)
        end
        handle:RegisterEvent("ADDON_LOADED", function(_, name)
            if name == "FarstriderLib" or name == "FarstriderLibData" then
                Route.Watch()
                nav.rebuilt = true
            elseif name == "Blizzard_WorldMap" then
                nav:HookWorldMap()
            end
        end)
        nav:HookWorldMap()
        nav:WatchCorpse(handle)
        nav:WatchQuests(handle)
        nav:WatchGroup(handle)
        nav:HookUnitMenus()
        nav:WatchShares(handle)
        nav:BuildFeeds()
        updater:Show()
        nav:Changed()
    end,
    onDisable = function()
        nav.active = false
        updater:Hide()
        nav:RemoveTomTom()
        nav.hijack, nav.route = nil, nil
        if nav.arrowFrame then nav.arrowFrame:Hide() end
        nav:ClearCorpse()
        nav:ClearQuest()
        nav:StopFollow()
        nav:RefreshPins()
        nav:UpdateFeeds()
    end,
    onProfile = function(saved)
        repair(saved)
        nav.db = saved
        changed()
    end,
    onCommand = onCommand,
})
nav.module = handle
nav.Repair = function(_, saved) return repair(saved) end

-- AuroNavigation's commands (Decision 6): /way [#mapID | zone] x y [title],
-- /way reset [all | zone], /way list; /cway (the closest) and /wayback
-- (here). x and y are 0-100 with dots or commas. Each slash command is taken
-- only if no other addon has it. Docs/Reviews/M19-AuroNavigation.md.
local _, nav = ...
local engine = AuroEngine
local Geo = nav.Geo

local Commands = {}
nav.Commands = Commands

-- Map names, squeezed (lower case, letters and digits only) -> map ID.
local names
local function squeeze(text) return (tostring(text):lower():gsub("[^%w]", "")) end
Commands.Squeeze = squeeze

local function mapNames()
    if names then return names end
    names = {}
    local map = C_Map
    if not map or type(map.GetMapInfo) ~= "function" then return names end
    local zoneTypes = Enum and Enum.UIMapType
    for id = 1, 2500 do
        local ok, info = pcall(map.GetMapInfo, id)
        if ok and type(info) == "table" and engine.SafeString(info.name) and info.name ~= "" then
            local key = squeeze(info.name)
            local current = names[key]
            -- Prefer zones and cities over dungeons and micro maps of the same name.
            local isZone = zoneTypes and (info.mapType == zoneTypes.Zone or info.mapType == zoneTypes.Continent)
            if not current or (isZone and not current.zone) then names[key] = { id = id, zone = isZone } end
        end
    end
    return names
end
Commands.ResetNames = function() names = nil end

-- A zone typed in full or as the start of a name; nil and the matches when
-- it is ambiguous.
function Commands.FindZone(text)
    local wanted = squeeze(text)
    if wanted == "" then return nil end
    local all = mapNames()
    if all[wanted] then return all[wanted].id end
    local matches = {}
    for key, entry in pairs(all) do
        if key:sub(1, #wanted) == wanted then matches[#matches + 1] = { key = key, id = entry.id } end
    end
    if #matches == 1 then return matches[1].id end
    table.sort(matches, function(a, b) return a.key < b.key end)
    return nil, matches
end

local function number(token)
    if not token then return nil end
    token = token:gsub(",", ".")
    if not token:match("^%d+%.?%d*$") and not token:match("^%.%d+$") then return nil end
    return tonumber(token)
end

-- Parses /way's arguments: mapID, x, y (0-1), title; or nil and a reason.
function Commands.Parse(text)
    text = text:match("^%s*(.-)%s*$")
    local tokens = {}
    -- "12.3, 45.6" and "12,3 45,6": commas between numbers separate them only
    -- when followed by a space.
    for token in text:gsub(",%s+", " "):gmatch("%S+") do
        -- "12.3,45.6": a comma between two numbers written with dots.
        local a, b = token:match("^(%d*%.%d+),(%d*%.?%d+)$")
        if a then
            tokens[#tokens + 1], tokens[#tokens + 2] = a, b
        else
            tokens[#tokens + 1] = token
        end
    end
    local mapID, start
    if tokens[1] and tokens[1]:match("^#%d+$") then
        mapID, start = tonumber(tokens[1]:sub(2)), 2
    else
        -- The zone is every word before the first pair of numbers.
        for i = 1, #tokens - 1 do
            if number(tokens[i]) and number(tokens[i + 1]) then start = i break end
        end
        if not start then return nil, "Give the coordinates: /way [zone] x y [title]." end
        if start > 1 then
            local zone = table.concat(tokens, " ", 1, start - 1)
            local found, matches = Commands.FindZone(zone)
            if not found then
                if matches and #matches > 1 then
                    local list = {}
                    for i = 1, math.min(5, #matches) do list[i] = matches[i].key end
                    return nil, "\"" .. zone .. "\" matches several zones: " .. table.concat(list, ", ") .. "."
                end
                return nil, "No zone is called \"" .. zone .. "\"."
            end
            mapID = found
        else
            mapID = Geo.PlayerMap()
            if not mapID then return nil, "Your map is unknown here; name the zone." end
        end
    end
    local x, y = number(tokens[start]), number(tokens[start + 1])
    if not x or not y or x > 100 or y > 100 then return nil, "Coordinates go from 0 to 100." end
    local title = #tokens >= start + 2 and table.concat(tokens, " ", start + 2) or nil
    return mapID, x / 100, y / 100, title
end

local function say(text) nav.handle:Say(text) end

local function list()
    if #nav.order == 0 then return say("no waypoints.") end
    for i, uid in ipairs(nav.order) do
        local distance = nav:Distance(uid)
        say(string.format("%d. %s - %s %.1f, %.1f%s%s", i, uid.title or "Waypoint", nav:MapName(uid[1]) or uid[1],
            uid[2] * 100, uid[3] * 100, distance and (", " .. Geo.FormatDistance(distance, nav.db.metric)) or "",
            uid == nav.arrow and " (arrow)" or ""))
    end
end

local function reset(argument)
    argument = (argument or ""):match("^%s*(.-)%s*$")
    if argument == "" or argument:lower() == "all" then
        local count = nav:ClearAll()
        return say(count .. " waypoint" .. (count == 1 and "" or "s") .. " removed.")
    end
    local mapID = Commands.FindZone(argument)
    if not mapID then return say("no zone is called \"" .. argument .. "\".") end
    local removed = 0
    local copy = {}
    for i, uid in ipairs(nav.order) do copy[i] = uid end
    for _, uid in ipairs(copy) do
        if uid[1] == mapID and nav:Remove(uid) then removed = removed + 1 end
    end
    say(removed .. " waypoint" .. (removed == 1 and "" or "s") .. " removed in " .. (nav:MapName(mapID) or argument) .. ".")
end

function Commands.Way(text)
    if not nav.active then return say("turn AuroNavigation on first: /auro enable nav.") end
    local word, rest = text:match("^(%S*)%s*(.-)$")
    word = (word or ""):lower()
    if text == "" then
        return say("/way [zone] x y [title]; /way list; /way reset [all | zone]; /cway; /wayback.")
    elseif word == "list" then
        return list()
    elseif word == "reset" then
        return reset(rest)
    end
    local mapID, x, y, title = Commands.Parse(text)
    if not mapID then return say(x) end
    return nav:Add(mapID, x, y, { title = title, from = "/way" })
end

function Commands.Closest()
    if not nav.active then return say("turn AuroNavigation on first: /auro enable nav.") end
    return nav.TomTom:SetClosestWaypoint(true)
end

function Commands.Back()
    if not nav.active then return say("turn AuroNavigation on first: /auro enable nav.") end
    local mapID, x, y = Geo.PlayerMap()
    if not x then return say("your position is unknown here.") end
    return nav:Add(mapID, x, y, { title = "Wayback", from = "/wayback" })
end

function Commands.Register()
    if Commands.registered then return end
    Commands.registered = true
    nav.slashes = {
        way = engine:RegisterSlash("nav_way", { "/way", "/tway" }, Commands.Way),
        closest = engine:RegisterSlash("nav_cway", { "/cway", "/closestway" }, Commands.Closest),
        back = engine:RegisterSlash("nav_wayback", { "/wayback", "/wayb" }, Commands.Back),
    }
end

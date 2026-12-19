-- AuroNavigation's geometry: the player's and a waypoint's world positions,
-- distance and direction, distance text, Chaikin rounding for the route line
-- and clipping to the minimap's edge. Docs/Reviews/M19-AuroNavigation.md.
--
-- World positions are in the client's vector terms: wx grows to the north,
-- wy to the west (C_Map.GetWorldPosFromMapPos; UnitPosition gives wx first).
-- Directions are radians counter-clockwise from north, like
-- GetPlayerFacing, so direction - facing turns the arrow (SetRotation).
local _, nav = ...
local engine = AuroEngine
local IsSecret, SafeNumber = engine.IsSecret, engine.SafeNumber

local Geo = {}
nav.Geo = Geo
local YARDS_TO_METRES = 0.9144
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local function call(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local function vectorXY(vector)
    if IsSecret(vector) or type(vector) ~= "table" and type(vector) ~= "userdata" then return nil end
    local ok, x, y = call(vector.GetXY, vector)
    if not ok then x, y = vector.x, vector.y end
    x, y = SafeNumber(x), SafeNumber(y)
    if not x or not y then return nil end
    return x, y
end

local function vector(x, y)
    if type(CreateVector2D) == "function" then return CreateVector2D(x, y) end
    return { x = x, y = y }
end

-- The player's map and position on it (0-1), or nil.
function Geo.PlayerMap()
    local map = C_Map
    if not map then return nil end
    local ok, mapID = call(map.GetBestMapForUnit, "player")
    mapID = ok and SafeNumber(mapID) or nil
    if not mapID then return nil end
    local okPosition, position = call(map.GetPlayerMapPosition, mapID, "player")
    if not okPosition then return mapID end
    local x, y = vectorXY(position)
    if not x or (x == 0 and y == 0) then return mapID end
    return mapID, x, y
end

-- A map position's world position: instance, wx, wy; or nil.
function Geo.World(mapID, x, y)
    local map = C_Map
    if not map or not SafeNumber(mapID) or not SafeNumber(x) or not SafeNumber(y) then return nil end
    local ok, instance, position = call(map.GetWorldPosFromMapPos, mapID, vector(x, y))
    instance = ok and SafeNumber(instance) or nil
    if not instance then return nil end
    local wx, wy = vectorXY(position)
    if not wx then return nil end
    return instance, wx, wy
end

-- A world position on a given map: x, y (0-1) or nil.
function Geo.MapPosition(instance, wx, wy, mapID)
    local map = C_Map
    if not map or type(map.GetMapPosFromWorldPos) ~= "function" then return nil end
    local ok, _, position = pcall(map.GetMapPosFromWorldPos, instance, vector(wx, wy), mapID)
    if not ok then return nil end
    return vectorXY(position)
end

-- UnitPosition's instance ids can differ from the map calls' for the same
-- place (HereBeDragons keeps overrides for it). Every instance id here is
-- the map calls'; UnitPosition's are translated: as learned where both
-- answer, else as the player's map gives it.
local mapInstanceOf = {}
Geo.mapInstanceOf = mapInstanceOf

local function unitPosition()
    local ok, wx, wy, _, instance = call(UnitPosition, "player")
    wx, wy, instance = ok and SafeNumber(wx) or nil, ok and SafeNumber(wy) or nil, ok and SafeNumber(instance) or nil
    if wx and wy and instance then return instance, wx, wy end
end

-- The map calls' instance id for one of UnitPosition's (or FarstriderLib's).
function Geo.MapInstance(instance, mapID)
    if mapInstanceOf[instance] then return mapInstanceOf[instance] end
    local mapInstance = mapID and Geo.World(mapID, 0.5, 0.5)
    return mapInstance or instance
end

-- The player's world position: instance, wx, wy; or nil. From the player's
-- map position through the same call as a waypoint's; UnitPosition only
-- where the map gives no position (instances), with its id translated.
function Geo.PlayerWorld()
    local mapID, x, y = Geo.PlayerMap()
    local unitInstance, ux, uy = unitPosition()
    if x then
        local instance, wx, wy = Geo.World(mapID, x, y)
        if instance then
            if unitInstance and unitInstance ~= instance and mapInstanceOf[unitInstance] ~= instance then
                mapInstanceOf[unitInstance] = instance
                if nav.handle then
                    nav.handle:Log("debug", "position.instance", string.format(
                        "UnitPosition gives instance %d where the map gives %d (map %d).", unitInstance, instance, mapID))
                end
            end
            return instance, wx, wy
        end
    end
    if not unitInstance then return nil end
    return Geo.MapInstance(unitInstance, mapID), ux, uy
end

function Geo.Facing()
    local ok, facing = call(GetPlayerFacing)
    return ok and SafeNumber(facing) or nil
end

-- Distance in yards and direction from a world position to another, or nil
-- when they are not in the same instance.
function Geo.Vector(instance, wx, wy, toInstance, tx, ty)
    if not instance or instance ~= toInstance then return nil end
    local north, west = tx - wx, ty - wy
    return math.sqrt(north * north + west * west), atan2(west, north)
end

-- From the player to a map position: yards, direction; or nil.
function Geo.ToMapPosition(mapID, x, y)
    local instance, wx, wy = Geo.PlayerWorld()
    if not instance then return nil end
    local toInstance, tx, ty = Geo.World(mapID, x, y)
    return Geo.Vector(instance, wx, wy, toInstance, tx, ty)
end

-- The arrow's turn: the direction against where the player faces.
function Geo.Turn(direction, facing)
    if not direction or not facing then return nil end
    local turn = (direction - facing) % (2 * math.pi)
    return turn
end

-- "123 yd", "1.2 km" and so on.
function Geo.FormatDistance(yards, metric)
    if not yards then return "" end
    if metric then
        local metres = yards * YARDS_TO_METRES
        if metres >= 1000 then return string.format("%.1f km", metres / 1000) end
        return string.format("%d m", math.floor(metres + 0.5))
    end
    return string.format("%d yd", math.floor(yards + 0.5))
end

-- "1:05" from seconds; nil past an hour or for nothing.
function Geo.FormatTime(seconds)
    if not seconds or seconds ~= seconds or seconds <= 0 or seconds >= 3600 then return nil end
    seconds = math.floor(seconds + 0.5)
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

-- Chaikin corner cutting on an open line of {x, y} points, keeping both
-- ends: each round replaces every inner corner with two points a quarter of
-- the way along its sides. Two rounds round the corners of a route.
function Geo.Chaikin(points, rounds)
    for _ = 1, rounds or 2 do
        if #points < 3 then return points end
        local result = { points[1] }
        for i = 1, #points - 1 do
            local a, b = points[i], points[i + 1]
            if i > 1 then result[#result + 1] = { a[1] * 0.75 + b[1] * 0.25, a[2] * 0.75 + b[2] * 0.25 } end
            if i < #points - 1 then result[#result + 1] = { a[1] * 0.25 + b[1] * 0.75, a[2] * 0.25 + b[2] * 0.75 } end
        end
        result[#result + 1] = points[#points]
        points = result
    end
    return points
end

-- A segment clipped to the square -r..r (Liang-Barsky): x1, y1, x2, y2 or nil.
function Geo.ClipSquare(x1, y1, x2, y2, r)
    local t0, t1 = 0, 1
    local dx, dy = x2 - x1, y2 - y1
    local checks = { { -dx, x1 + r }, { dx, r - x1 }, { -dy, y1 + r }, { dy, r - y1 } }
    for _, check in ipairs(checks) do
        local p, q = check[1], check[2]
        if p == 0 then
            if q < 0 then return nil end
        else
            local t = q / p
            if p < 0 then
                if t > t1 then return nil end
                if t > t0 then t0 = t end
            else
                if t < t0 then return nil end
                if t < t1 then t1 = t end
            end
        end
    end
    return x1 + t0 * dx, y1 + t0 * dy, x1 + t1 * dx, y1 + t1 * dy
end

-- A segment clipped to the circle of radius r: x1, y1, x2, y2 or nil.
function Geo.ClipCircle(x1, y1, x2, y2, r)
    local dx, dy = x2 - x1, y2 - y1
    local a = dx * dx + dy * dy
    local inside1, inside2 = x1 * x1 + y1 * y1 <= r * r, x2 * x2 + y2 * y2 <= r * r
    if inside1 and inside2 then return x1, y1, x2, y2 end
    if a == 0 then return nil end
    local b = 2 * (x1 * dx + y1 * dy)
    local c = x1 * x1 + y1 * y1 - r * r
    local disc = b * b - 4 * a * c
    if disc < 0 then return nil end
    local root = math.sqrt(disc)
    local ta, tb = (-b - root) / (2 * a), (-b + root) / (2 * a)
    local t0, t1 = math.max(0, ta), math.min(1, tb)
    if t0 > t1 then return nil end
    return x1 + t0 * dx, y1 + t0 * dy, x1 + t1 * dx, y1 + t1 * dy
end

-- A point pushed back onto the edge (for a pin past the minimap's edge).
function Geo.ToEdge(x, y, r, square)
    if square then
        local m = math.max(math.abs(x), math.abs(y))
        if m <= r then return x, y, false end
        return x * r / m, y * r / m, true
    end
    local d = math.sqrt(x * x + y * y)
    if d <= r then return x, y, false end
    return x * r / d, y * r / d, true
end

-- AuroNavigation's waypoints: adding (with TomTom's options and callback
-- shapes), keys and duplicates, removing, the arrow's target, the closest,
-- distance callbacks and saving per character.
local _, nav = ...
local engine = AuroEngine
local Geo = nav.Geo
local SafeNumber = engine.SafeNumber

-- [mapID][key] = uid, as TomTom's waypoints table; and the add order.
nav.waypoints = {}
nav.order = {}

local function validPosition(m, x, y)
    m, x, y = SafeNumber(m), SafeNumber(x), SafeNumber(y)
    if not m or m < 1 or m % 1 ~= 0 or not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return m, x, y
end

function nav:KeyArgs(m, x, y, title)
    return string.format("%d:%d:%d:%s", m, math.floor(x * 1000000 + 0.5), math.floor(y * 1000000 + 0.5),
        tostring(title))
end

function nav:Key(uid)
    return self:KeyArgs(uid[1], uid[2], uid[3], uid.title)
end

function nav:MapName(m)
    local map = C_Map
    if not map then return nil end
    local ok, info = pcall(map.GetMapInfo, m)
    local name = ok and type(info) == "table" and engine.SafeString(info.name) or nil
    return name
end

function nav:IsValid(uid)
    if type(uid) ~= "table" or not SafeNumber(uid[1]) then return false end
    local byMap = self.waypoints[uid[1]]
    return byMap ~= nil and byMap[self:Key(uid)] == uid
end

function nav:Exists(m, x, y, title)
    m, x, y = validPosition(m, x, y)
    if not m then return false end
    local byMap = self.waypoints[m]
    return byMap ~= nil and byMap[self:KeyArgs(m, x, y, title)] ~= nil
end

-- Callbacks: TomTom's shapes, so other addons' own callbacks work.
local function clearOnArrival(_, uid, _, _, lastDistance)
    -- Only when the player walked in; a waypoint set where you stand stays.
    if lastDistance and not (UnitOnTaxi and UnitOnTaxi("player")) then nav:Remove(uid) end
end

local function arrived(_, uid)
    if nav.db and nav.db.arrivalSound and uid == nav.arrow and PlaySound and SOUNDKIT then
        pcall(PlaySound, SOUNDKIT.MAP_PING or 3175)
    end
end

local function pinClick(_, uid, pin, button)
    if button == "RightButton" then nav:PinMenu(pin, uid) else nav:SetArrow(uid) end
end

local function pinTooltip(_, tooltip, uid, distance)
    tooltip:SetText(uid.title or "Waypoint")
    local zone = nav:MapName(uid[1]) or ("Map " .. uid[1])
    tooltip:AddLine(string.format("%s %.1f, %.1f", zone, uid[2] * 100, uid[3] * 100), 1, 1, 1)
    if distance then tooltip:AddLine(Geo.FormatDistance(distance, nav.db and nav.db.metric) .. " away", 0.8, 0.8, 0.8) end
    if uid.from then tooltip:AddLine("From " .. tostring(uid.from), 0.6, 0.6, 0.6) end
    tooltip:AddLine("Click: point the arrow here. Right-click: remove or send.", 0.6, 0.6, 0.6, true)
    tooltip:Show()
end

function nav:DefaultCallbacks(opts)
    opts = opts or {}
    local db = self.db or {}
    local clear = SafeNumber(opts.cleardistance) or db.clearDistance or 10
    local arrival = SafeNumber(opts.arrivaldistance) or db.arrivalDistance or 15
    local callbacks = {
        minimap = { onclick = pinClick, tooltip_show = pinTooltip, tooltip_update = pinTooltip },
        world = { onclick = pinClick, tooltip_show = pinTooltip, tooltip_update = pinTooltip },
        distance = {},
    }
    if clear > 0 and clear == arrival then
        callbacks.distance[clear] = function(...) clearOnArrival(...); arrived(...) end
    else
        if clear > 0 then callbacks.distance[clear] = clearOnArrival end
        if arrival > 0 then callbacks.distance[arrival] = arrived end
    end
    return callbacks
end

local function announce(uid)
    local zone = nav:MapName(uid[1]) or ("map " .. uid[1])
    local label = uid.title and (uid.title .. " - ") or ""
    nav.handle:Say(string.format("waypoint added (%s%.2f, %.2f) in %s.", label, uid[2] * 100, uid[3] * 100, zone))
end

-- Adds a waypoint at map m, x and y (0-1). Returns the uid, or nil.
function nav:Add(m, x, y, opts)
    m, x, y = validPosition(m, x, y)
    if not m then return nil end
    opts = type(opts) == "table" and opts or {}
    local db = self.db
    local title = opts.title
    if title == nil then title = opts.desc end
    if title ~= nil then title = tostring(title) end
    local key = self:KeyArgs(m, x, y, title)
    local byMap = self.waypoints[m]
    if byMap and byMap[key] then return byMap[key] end
    local uid = { m, x, y, title = title }
    for field, value in pairs(opts) do
        if uid[field] == nil and type(field) == "string" then uid[field] = value end
    end
    if uid.persistent == nil then uid.persistent = db.persistent end
    if uid.minimap == nil then uid.minimap = db.minimapPins end
    if uid.world == nil then uid.world = db.worldPins end
    if uid.crazy == nil then uid.crazy = db.autoArrow end
    uid.cleardistance = SafeNumber(uid.cleardistance) or db.clearDistance
    uid.arrivaldistance = SafeNumber(uid.arrivaldistance) or db.arrivalDistance
    if type(uid.callbacks) ~= "table" then uid.callbacks = self:DefaultCallbacks(uid) end
    self.waypoints[m] = byMap or {}
    self.waypoints[m][key] = uid
    self.order[#self.order + 1] = uid
    if uid.persistent then self:Save() end
    if uid.crazy then self:SetArrow(uid) end
    if not uid.silent and db.announce then announce(uid) end
    self.handle:Log("action", "waypoint.add", "Waypoint added" .. (uid.from and (" by " .. tostring(uid.from)) or "") .. ".")
    self:Changed()
    return uid
end

-- By key, as TomTom does: an addon may hand back a copy it saved before a
-- reload (Questie does), and that removes the waypoint restored there.
function nav:Remove(uid)
    if type(uid) ~= "table" then return false end
    local m = SafeNumber(uid[1])
    local byMap = m and self.waypoints[m]
    local key = m and self:Key(uid)
    if byMap and key and byMap[key] then uid = byMap[key] end
    local found = byMap and byMap[key] == uid
    if found then
        byMap[key] = nil
        if next(byMap) == nil then self.waypoints[m] = nil end
    end
    for i = #self.order, 1, -1 do
        if self.order[i] == uid then table.remove(self.order, i) end
    end
    if uid.persistent then self:Save() end
    if self.arrow == uid then
        self.arrow = nil
        self.route = nil
        if self.db.nextClosest then self:SetArrow(self:Closest()) end
    end
    self:Changed()
    return found == true
end

-- Moves uid to map m, x and y, keeping it (and the arrow on it). False when
-- the position is invalid or another waypoint of that name is already there.
function nav:Move(uid, m, x, y)
    if not self:IsValid(uid) then return false end
    m, x, y = validPosition(m, x, y)
    if not m then return false end
    local key = self:KeyArgs(m, x, y, uid.title)
    if self.waypoints[m] and self.waypoints[m][key] then return self.waypoints[m][key] == uid end
    local byMap = self.waypoints[uid[1]]
    byMap[self:Key(uid)] = nil
    if next(byMap) == nil then self.waypoints[uid[1]] = nil end
    uid[1], uid[2], uid[3] = m, x, y
    self.waypoints[m] = self.waypoints[m] or {}
    self.waypoints[m][key] = uid
    if uid.persistent then self:Save() end
    self:Changed()
    return true
end

function nav:ClearAll()
    local list = {}
    for i, uid in ipairs(self.order) do list[i] = uid end
    local nextClosest = self.db.nextClosest
    self.db.nextClosest = false
    for _, uid in ipairs(list) do self:Remove(uid) end
    self.db.nextClosest = nextClosest
    self.arrow, self.route = nil, nil
    self:Save()
    self:Changed()
    return #list
end

-- Points the arrow at uid (nil: nothing).
function nav:SetArrow(uid, arrival, title)
    if uid ~= nil and not self:IsValid(uid) then return false end
    if arrival then uid.arrivaldistance = SafeNumber(arrival) or uid.arrivaldistance end
    if title and uid then uid.arrowTitle = tostring(title) end
    if self.arrow ~= uid then
        self.arrow = uid
        self.route, self.speed, self.lastSample = nil, nil, nil
    end
    self:Changed()
    return true
end

-- Yards and direction from the player to uid, or nil.
function nav:Distance(uid)
    if type(uid) ~= "table" then return nil end
    return Geo.ToMapPosition(uid[1], uid[2], uid[3])
end

function nav:Closest()
    local best, bestDistance
    for _, uid in ipairs(self.order) do
        local distance = self:Distance(uid)
        if distance and (not bestDistance or distance < bestDistance) then best, bestDistance = uid, distance end
    end
    return best, bestDistance
end

-- Runs distance callbacks: each range is called once on entering it.
function nav:CheckDistances()
    local list = {}
    for i, uid in ipairs(self.order) do list[i] = uid end
    for _, uid in ipairs(list) do
        local ranges = type(uid.callbacks) == "table" and uid.callbacks.distance
        if type(ranges) == "table" and next(ranges) ~= nil and self:IsValid(uid) then
            local distance = self:Distance(uid)
            if distance then
                local inside
                for range in pairs(ranges) do
                    if type(range) == "number" and distance <= range and (not inside or range < inside) then
                        inside = range
                    end
                end
                local last = uid.lastDistance
                if inside and inside ~= uid.lastRange and (not uid.lastRange or inside < uid.lastRange) then
                    uid.lastRange = inside
                    local ok, failure = pcall(ranges[inside], "distance", uid, inside, distance, last)
                    if not ok then self.handle:Log("warn", "waypoint.callback", tostring(failure)) end
                elseif not inside then
                    uid.lastRange = nil
                end
                uid.lastDistance = distance
            end
        end
    end
end

-- Persistent waypoints, per character.
function nav:Save()
    if not self.saved then return end
    local list = {}
    for _, uid in ipairs(self.order) do
        if uid.persistent then
            list[#list + 1] = { uid[1], uid[2], uid[3], title = uid.title, from = uid.from }
        end
    end
    self.saved.waypoints = list
end

function nav:Restore()
    if not self.saved or self.restored then return end
    self.restored = true
    local list = type(self.saved.waypoints) == "table" and self.saved.waypoints or {}
    local arrowed = self.arrow
    for _, entry in ipairs(list) do
        if type(entry) == "table" then
            self:Add(entry[1], entry[2], entry[3], { title = entry.title, from = entry.from, persistent = true,
                silent = true, crazy = false })
        end
    end
    if not arrowed and self.db.autoArrow and #self.order > 0 then self:SetArrow(self:Closest() or self.order[1]) end
end

-- Something changed: the route and the pins follow.
function nav:Changed()
    self.dirty = true
    if self.RefreshPins then self:RefreshPins() end
    if self.RefreshArrow then self:RefreshArrow() end
end

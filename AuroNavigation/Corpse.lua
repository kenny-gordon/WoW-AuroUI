-- AuroNavigation's corpse arrow: once you release, a waypoint on your corpse
-- takes the arrow, as TomTom's does; it goes when you are alive again, and
-- the arrow returns to the waypoint it pointed at before.
local _, nav = ...
local Geo = nav.Geo
local SafeNumber = AuroEngine.SafeNumber

local TITLE = "Your corpse"
local RETRY = 2

-- The corpse's position on the map you are on, or nil (another map, or not
-- dead).
local function corpsePosition()
    local m = Geo.PlayerMap()
    if not m or type(C_DeathInfo) ~= "table" or type(C_DeathInfo.GetCorpseMapPosition) ~= "function" then
        return nil
    end
    local ok, position = pcall(C_DeathInfo.GetCorpseMapPosition, m)
    if not ok or type(position) ~= "table" then return nil end
    local x, y
    if type(position.GetXY) == "function" then x, y = position:GetXY() else x, y = position.x, position.y end
    x, y = SafeNumber(x), SafeNumber(y)
    if not x or not y or (x == 0 and y == 0) then return nil end
    return m, x, y
end

local function isGhost()
    return UnitIsGhost and UnitIsGhost("player") and true or false
end

function nav:ClearCorpse()
    local uid = self.corpse
    self.corpse, self.corpseRetry = nil, nil
    if not uid then return end
    local before = self.beforeCorpse
    self.beforeCorpse = nil
    if self:IsValid(uid) then self:Remove(uid) end
    if before and self:IsValid(before) then self:SetArrow(before) end
end

-- Sets the corpse waypoint when you are a ghost and the corpse is on your
-- map; otherwise tries again a little later.
function nav:CheckCorpse(now)
    if not self.active then return end
    if not self.db.corpseArrow or not isGhost() then
        if self.corpse then self:ClearCorpse() end
        return
    end
    -- Set once a death: removed by hand, it stays removed.
    if self.corpse then return end
    now = now or GetTime()
    if self.corpseRetry and now < self.corpseRetry then return end
    local m, x, y = corpsePosition()
    if not m then
        self.corpseRetry = now + RETRY
        return
    end
    self.corpseRetry = nil
    local before = self.arrow
    local uid = self:Add(m, x, y, { title = TITLE, from = "AuroNavigation", persistent = false, silent = true,
        crazy = true, cleardistance = 0 })
    if uid then
        self.corpse = uid
        if before ~= uid then self.beforeCorpse = before end
    end
end

-- Events: releasing (PLAYER_ALIVE fires as you become a ghost) and coming
-- back (PLAYER_UNGHOST, PLAYER_ALIVE at a spirit healer). The update loop
-- calls CheckCorpse too, for a corpse on a map you reach later.
function nav:WatchCorpse(handle)
    local function check() nav.corpseRetry = nil; nav:CheckCorpse() end
    for _, event in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
        handle:RegisterEvent(event, check)
    end
    check()
end

-- AuroNavigation's group arrow: the arrow follows a party or raid member as
-- they move. Started from "Navigate to" in a group member's right-click menu,
-- from
-- /auro nav <name> or /auro nav target, or from the key binding "Navigate to
-- your target". It stops when they leave the group, when you remove the
-- waypoint, or with /auro nav stop.
--
-- Their position comes from the map (C_Map.GetBestMapForUnit and
-- GetPlayerMapPosition for their unit). The game hides group members'
-- positions inside dungeons and raids: there the waypoint stays where they
-- were last seen, and the arrow says so.
local _, nav = ...
local engine = AuroEngine
local SafeNumber, SafeString = engine.SafeNumber, engine.SafeString

local Follow = {}
nav.Follow = Follow

local FROM = "Group member"
local SAME = 0.0002
-- Blizzard's unit menus. Any unit frame whose right-click opens the game's
-- unit menu shows the entry: Blizzard's, AuroFrames' and other addons'
-- alike, so this needs no unit frame module. The entry shows only for a
-- group member, whichever menu it is.
local MENUS = { "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_RAID", "MENU_UNIT_PLAYER",
    "MENU_UNIT_FRIEND", "MENU_UNIT_TARGET", "MENU_UNIT_FOCUS" }

local function call(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local function say(text) if nav.handle then nav.handle:Say(text) end end

local function guidOf(unit)
    local ok, guid = call(UnitGUID, unit)
    guid = ok and SafeString(guid) or nil
    if guid and guid ~= "" then return guid end
    return nil
end

local function nameOf(unit)
    local ok, name = call(UnitName, unit)
    name = ok and SafeString(name) or nil
    if not name or name == "" then return nil end
    if type(Ambiguate) == "function" then
        local okShort, short = pcall(Ambiguate, name, "short")
        if okShort and SafeString(short) then name = short end
    end
    return name
end

-- The group's unit tokens, without you.
function Follow.Units()
    local list = {}
    local inRaid = IsInRaid and IsInRaid()
    if inRaid then
        for i = 1, 40 do list[#list + 1] = "raid" .. i end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do list[#list + 1] = "party" .. i end
    end
    local kept = {}
    for _, unit in ipairs(list) do
        local okExists, exists = call(UnitExists, unit)
        local okSelf, isSelf = call(UnitIsUnit, unit, "player")
        if okExists and exists and not (okSelf and isSelf) then kept[#kept + 1] = unit end
    end
    return kept
end

-- The unit token of the group member with this GUID, or nil.
function Follow.UnitFor(guid)
    if not guid then return nil end
    for _, unit in ipairs(Follow.Units()) do
        if guidOf(unit) == guid then return unit end
    end
    return nil
end

-- A group member by name: whole name (case ignored), else the only name
-- starting with it. unit, or nil and a reason.
function Follow.Find(text)
    local wanted = tostring(text or ""):lower():gsub("%-.*$", "")
    if wanted == "" then return nil, "name a group member." end
    local starts = {}
    for _, unit in ipairs(Follow.Units()) do
        local name = nameOf(unit)
        local lower = name and name:lower()
        if lower == wanted then return unit end
        if lower and lower:sub(1, #wanted) == wanted then starts[#starts + 1] = unit end
    end
    if #starts == 1 then return starts[1] end
    if #starts > 1 then return nil, "\"" .. text .. "\" matches several group members; type more of the name." end
    return nil, "no one in your group is called \"" .. text .. "\"."
end

-- Where a group member is: mapID, x, y; or nil (hidden, or elsewhere).
function Follow.Position(unit)
    local map = C_Map
    if not map then return nil end
    local ok, mapID = call(map.GetBestMapForUnit, unit)
    mapID = ok and SafeNumber(mapID) or nil
    if not mapID then return nil end
    local okPosition, position = call(map.GetPlayerMapPosition, mapID, unit)
    if not okPosition or position == nil or engine.IsSecret(position) then return nil end
    local okXY, x, y = call(position.GetXY, position)
    if not okXY then x, y = position.x, position.y end
    x, y = SafeNumber(x), SafeNumber(y)
    if not x or not y or (x == 0 and y == 0) or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return mapID, x, y
end

function nav:IsFollowing(unit)
    return self.follow ~= nil and unit ~= nil and guidOf(unit) == self.follow.guid
end

-- Starts following a group member's unit. True, or false and a reason.
function nav:FollowUnit(unit)
    if not self.active then return false, "turn AuroNavigation on first: /auro enable nav." end
    if self:InBattleground() then return false, "the arrow is hidden in battlegrounds." end
    local guid = unit and guidOf(unit)
    local member = guid and Follow.UnitFor(guid)
    if not member then return false, "that is not a member of your group." end
    local name = nameOf(member) or "Group member"
    if self.follow and self.follow.guid == guid then return true end
    self:StopFollow()
    local before = self.arrow
    self.follow = { guid = guid, name = name, unit = member, before = before }
    self:CheckFollow()
    if self.follow and not self.follow.uid then
        say("the arrow follows " .. name .. " once the game shows where they are (it hides group members "
            .. "inside dungeons and raids).")
    else
        say("the arrow follows " .. name .. ". /auro nav stop ends it.")
    end
    self.handle:Log("action", "follow.start", "Following a group member.")
    return true
end

-- Stops following. reason: said in chat, if given.
function nav:StopFollow(reason)
    local follow = self.follow
    if not follow then return end
    self.follow = nil
    local uid = follow.uid
    if uid and self:IsValid(uid) then
        local hadArrow = self.arrow == uid
        local nextClosest = self.db.nextClosest
        if hadArrow then self.db.nextClosest = false end
        self:Remove(uid)
        self.db.nextClosest = nextClosest
        if hadArrow then
            local before = follow.before
            if before and self:IsValid(before) then self:SetArrow(before)
            elseif nextClosest then self:SetArrow(self:Closest()) end
        end
    end
    if reason then say(reason) end
end

-- Keeps the waypoint on the member: moved as they move, left where they
-- were last seen while their position is hidden.
function nav:CheckFollow()
    local follow = self.follow
    if not follow or not self.active then return end
    local uid = follow.uid
    if uid and not self:IsValid(uid) then
        -- Removed by hand (the arrow's menu, /way reset): following ends.
        follow.uid = nil
        return self:StopFollow()
    end
    local unit = follow.unit
    if not unit or guidOf(unit) ~= follow.guid then unit = Follow.UnitFor(follow.guid) end
    if not unit then return self:StopFollow(follow.name .. " left your group; the arrow stops following.") end
    follow.unit = unit
    local m, x, y = Follow.Position(unit)
    if not m then
        if uid then uid.arrowTitle = follow.name .. " (last seen here)" end
        return
    end
    if not uid then
        local new = self:Add(m, x, y, { title = follow.name, from = FROM, persistent = false, silent = true,
            crazy = false, world = false, minimap = false, cleardistance = 0, follow = true })
        if not new then return end
        follow.uid = new
        self:SetArrow(new)
        return
    end
    uid.arrowTitle = nil
    if uid[1] ~= m or math.abs(uid[2] - x) >= SAME or math.abs(uid[3] - y) >= SAME then
        self:Move(uid, m, x, y)
    end
end

-- "Navigate to" in a group member's right-click menu.
local function addMenuEntry(_, root, context)
    if not nav.active or not nav.db or not nav.db.followMenu or type(root) ~= "table" then return end
    if type(context) ~= "table" or nav:InBattleground() then return end
    local unit = SafeString(context.unit)
    if not unit then
        local name = SafeString(context.name)
        unit = name and Follow.Find(name) or nil
    end
    if not unit or not Follow.UnitFor(guidOf(unit)) then return end
    if type(root.CreateDivider) == "function" then root:CreateDivider() end
    if nav:IsFollowing(unit) then
        root:CreateButton("Stop navigating", function() nav:StopFollow() end)
    else
        root:CreateButton("Navigate to", function()
            local ok, problem = nav:FollowUnit(unit)
            if not ok then say(problem) end
        end)
    end
end

function nav:HookUnitMenus()
    if self.unitMenusHooked then return end
    local menus = rawget(_G, "Menu")
    if type(menus) ~= "table" or type(menus.ModifyMenu) ~= "function" then return end
    self.unitMenusHooked = true
    for _, tag in ipairs(MENUS) do
        local ok, failure = pcall(menus.ModifyMenu, tag, addMenuEntry)
        if not ok then self.handle:Log("warn", "follow.menu", tostring(failure)) end
    end
end

-- /auro nav <name>, /auro nav target, and the key binding.
function Follow.Command(text)
    text = tostring(text or ""):match("^%s*(.-)%s*$")
    local unit, problem
    if text:lower() == "target" then
        unit = Follow.UnitFor(guidOf("target"))
        if not unit then problem = "target a member of your group first." end
    else
        unit, problem = Follow.Find(text)
    end
    if not unit then
        say(problem)
        return false
    end
    local ok, failure = nav:FollowUnit(unit)
    if not ok then say(failure) end
    return ok
end

-- The key binding: your target, or stop if you already follow them.
function Follow.Binding()
    if not nav.active then return say("turn AuroNavigation on first: /auro enable nav.") end
    if nav:IsFollowing("target") then return nav:StopFollow("the arrow stops following.") end
    return Follow.Command("target")
end

function nav:WatchGroup(handle)
    handle:RegisterEvent("GROUP_ROSTER_UPDATE", function()
        if nav.follow then nav.follow.unit = nil end
        nav:CheckFollow()
    end)
end

-- Key binding names (Bindings.xml): shown under AddOns in Key Bindings.
_G.BINDING_HEADER_AURONAVIGATION = "AuroNavigation"
_G.BINDING_NAME_AURONAVIGATION_FOLLOW_TARGET = "Navigate to your target (group member)"
_G.AuroNavigation_FollowTarget = function() Follow.Binding() end

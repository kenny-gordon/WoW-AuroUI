-- AuroNavigation's quest arrow: points at the quest you focus in Blizzard's
-- quest tracker (the super-tracked quest), or else the closest quest you
-- track, from the game's own quest markers. No quest addon is needed.
--
-- The position, in order: the quest's marker on your map
-- (C_QuestLog.GetQuestsOnMap, an objective area or the turn-in), Blizzard's
-- next step towards it on your map (C_QuestLog.GetNextWaypointForMap, such
-- as a zone exit), its next waypoint anywhere (C_QuestLog.GetNextWaypoint),
-- then the marker on the quest's own map (GetQuestUiMapID). Every call is
-- guarded: a client without one skips it.
local _, nav = ...
local engine = AuroEngine
local SafeNumber, SafeString = engine.SafeNumber, engine.SafeString

local Quest = {}
nav.Quest = Quest

local RECHECK = 2
local SAME = 0.0005

local function call(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local function position(x, y)
    x, y = SafeNumber(x), SafeNumber(y)
    if not x or not y or (x == 0 and y == 0) or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return x, y
end

-- The focused quest, or nil.
function Quest.SuperTracked()
    local ok, questID = call(C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID)
    questID = ok and SafeNumber(questID) or nil
    if questID and questID > 0 then return questID end
    return nil
end

-- The quests in the tracker, in its order.
function Quest.Watched()
    local list = {}
    local ok, count = call(C_QuestLog and C_QuestLog.GetNumQuestWatches)
    count = ok and SafeNumber(count) or 0
    for i = 1, math.min(count, 50) do
        local okID, questID = call(C_QuestLog.GetQuestIDForQuestWatchIndex, i)
        questID = okID and SafeNumber(questID) or nil
        if questID and questID > 0 then list[#list + 1] = questID end
    end
    return list
end

function Quest.Title(questID)
    local ok, title = call(C_QuestLog and C_QuestLog.GetTitleForQuestID, questID)
    title = ok and SafeString(title) or nil
    if title and title ~= "" then return title end
    return "Quest " .. questID
end

-- The quest markers on a map, by quest: x, y. Kept for one check.
local function markers(cache, mapID)
    if cache[mapID] then return cache[mapID] end
    local byQuest = {}
    cache[mapID] = byQuest
    local ok, list = call(C_QuestLog and C_QuestLog.GetQuestsOnMap, mapID)
    if not ok or type(list) ~= "table" then return byQuest end
    for _, info in ipairs(list) do
        local questID = type(info) == "table" and SafeNumber(info.questID)
        if questID and not byQuest[questID] then
            local x, y = position(info.x, info.y)
            if x then byQuest[questID] = { x, y } end
        end
    end
    return byQuest
end

-- Where to point for questID: mapID, x, y and whether it is a step on the
-- way (not the quest's own marker); or nil.
function Quest.Position(questID, cache)
    cache = cache or {}
    local here = nav.Geo.PlayerMap()
    if here then
        local marker = markers(cache, here)[questID]
        if marker then return here, marker[1], marker[2], false end
        local ok, x, y = call(C_QuestLog and C_QuestLog.GetNextWaypointForMap, questID, here)
        if ok then
            x, y = position(x, y)
            if x then return here, x, y, true end
        end
    end
    local ok, mapID, x, y = call(C_QuestLog and C_QuestLog.GetNextWaypoint, questID)
    mapID = ok and SafeNumber(mapID) or nil
    if mapID and mapID > 0 then
        x, y = position(x, y)
        if x then return mapID, x, y, true end
    end
    local okMap, questMap = call(GetQuestUiMapID, questID)
    questMap = okMap and SafeNumber(questMap) or nil
    if questMap and questMap > 0 and questMap ~= here then
        local marker = markers(cache, questMap)[questID]
        if marker then return questMap, marker[1], marker[2], false end
    end
    return nil
end

-- The quest to point at: the focused one if it has a position, else the
-- closest tracked one. questID, mapID, x, y, step; or nil.
function Quest.Target()
    local cache = {}
    local focused = Quest.SuperTracked()
    if focused then
        local m, x, y, step = Quest.Position(focused, cache)
        if m then return focused, m, x, y, step end
    end
    local best, bestDistance
    for _, questID in ipairs(Quest.Watched()) do
        if questID ~= focused then
            local m, x, y, step = Quest.Position(questID, cache)
            if m then
                local distance = nav.Geo.ToMapPosition(m, x, y)
                if not best or (distance and (not bestDistance or distance < bestDistance)) then
                    best, bestDistance = { questID, m, x, y, step }, distance
                end
            end
        end
    end
    if best then return best[1], best[2], best[3], best[4], best[5] end
    return nil
end

local function stepTitle(questID)
    local ok, text = call(C_QuestLog and C_QuestLog.GetNextWaypointText, questID)
    text = ok and SafeString(text) or nil
    if text and text ~= "" then return text end
    return nil
end

function nav:ClearQuest()
    local uid = self.quest
    self.quest, self.questID = nil, nil
    if uid and self:IsValid(uid) then self:Remove(uid) end
end

-- Keeps the quest waypoint on the target. It takes the arrow when it is
-- new and the arrow is free, or when you focus another quest; a waypoint of
-- your own keeps the arrow otherwise. Removed by hand, it stays removed
-- until the target is another quest.
function nav:CheckQuest(now)
    if not self.active then return end
    if not self.db.questArrow then
        if self.quest then self:ClearQuest() end
        self.questDismissed = nil
        return
    end
    now = now or GetTime()
    if not self.questDirty and self.questNext and now < self.questNext then return end
    self.questDirty, self.questNext = nil, now + RECHECK
    local chosen = self.questChosen
    self.questChosen = nil

    local questID, m, x, y, step = Quest.Target()
    local uid = self.quest
    if uid and not self:IsValid(uid) then
        -- Removed by hand (or /way reset): not put back for this quest.
        self.questDismissed, self.quest, uid = self.questID, nil, nil
    end
    if not questID then
        if uid then self:ClearQuest() end
        return
    end
    if questID ~= self.questDismissed then self.questDismissed = nil end
    if self.questDismissed then return end
    if uid and self.questID == questID and uid[1] == m and math.abs(uid[2] - x) < SAME
        and math.abs(uid[3] - y) < SAME then
        return
    end

    local hadArrow = uid ~= nil and self.arrow == uid
    local takeArrow = hadArrow or (not self.corpse and (self.arrow == nil or (chosen and questID ~= self.questID)))
    local title = Quest.Title(questID)
    local new = self:Add(m, x, y, { title = title, from = "Quest tracking", persistent = false, silent = true,
        crazy = false, world = false, minimap = false, cleardistance = 0, questID = questID })
    -- nil, or a waypoint of yours at the very same place and name.
    if not new or new.from ~= "Quest tracking" then return end
    new.arrowTitle = step and stepTitle(questID) and (title .. ": " .. stepTitle(questID)) or nil
    self.quest, self.questID = new, questID
    if takeArrow then self:SetArrow(new) end
    if uid and uid ~= new and self:IsValid(uid) then
        -- Moved: the old one goes without the arrow jumping elsewhere.
        if self.arrow == uid then self:SetArrow(new) end
        self:Remove(uid)
    end
end

-- Quest events mark the target for checking; the update loop checks it.
function nav:WatchQuests(handle)
    local function dirty() nav.questDirty = true end
    for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "QUEST_POI_UPDATE", "QUEST_REMOVED",
        "QUEST_TURNED_IN", "QUEST_ACCEPTED" }) do
        handle:RegisterEvent(event, dirty)
    end
    handle:RegisterEvent("SUPER_TRACKING_CHANGED", function()
        nav.questDirty, nav.questChosen = true, true
    end)
    dirty()
    self:CheckQuest()
end

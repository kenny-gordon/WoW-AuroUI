-- Progress readers (ENG-124): experience, reputation and honor, for
-- AuroBars' status bars now and AuroPanel's strips later (M10). Each reader
-- returns a plain table or nil when there is nothing to show. Every client
-- call is wrapped; a restricted or missing value reads as nothing.
local _, engine = ...
local Progress = {}
engine.Progress = Progress
local SafeNumber, SafeString, IsSecret = engine.SafeNumber, engine.SafeString, engine.IsSecret
local unpack = unpack or table.unpack

-- The events that change each reader's answer.
Progress.EVENTS = {
    xp = { "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD",
        "ENABLE_XP_GAIN", "DISABLE_XP_GAIN", "QUEST_LOG_UPDATE", "PLAYER_UPDATE_RESTING" },
    reputation = { "UPDATE_FACTION", "PLAYER_ENTERING_WORLD", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" },
    honor = { "HONOR_XP_UPDATE", "HONOR_LEVEL_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP" },
}

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local result = { pcall(fn, ...) }
    if not result[1] then return nil end
    return unpack(result, 2, 7)
end

function Progress:Level()
    return SafeNumber(call(UnitLevel, "player"), 0)
end

function Progress:MaxLevel()
    local level = SafeNumber(call(GetMaxLevelForPlayerExpansion))
        or SafeNumber(call(GetMaxPlayerLevel)) or SafeNumber(MAX_PLAYER_LEVEL)
    return level
end

function Progress:AtMaxLevel()
    local max = self:MaxLevel()
    return max ~= nil and self:Level() >= max
end

-- Experience the quests ready to hand in would give.
function Progress:QuestXP()
    local log = C_QuestLog
    if type(log) ~= "table" or type(GetQuestLogRewardXP) ~= "function" then return 0 end
    local total = 0
    for i = 1, SafeNumber(call(log.GetNumQuestLogEntries), 0) do
        local info = call(log.GetInfo, i)
        local id = type(info) == "table" and engine.CanAccessTable(info) and not info.isHeader
            and SafeNumber(info.questID)
        if id and call(log.ReadyForTurnIn, id) == true then
            total = total + SafeNumber(call(GetQuestLogRewardXP, id), 0)
        end
    end
    return total
end

-- { current, max, rested, quest, level } below the level cap, while gaining.
function Progress:XP()
    if self:AtMaxLevel() or call(IsXPUserDisabled) == true then return nil end
    local current, max = SafeNumber(call(UnitXP, "player")), SafeNumber(call(UnitXPMax, "player"))
    if not current or not max or max <= 0 then return nil end
    return {
        kind = "xp", current = current, max = max, level = self:Level(),
        rested = SafeNumber(call(GetXPExhaustion), 0), quest = self:QuestXP(),
    }
end

local function standingLabel(reaction)
    local label = _G["FACTION_STANDING_LABEL" .. reaction]
    return SafeString(label, tostring(reaction))
end

local function reactionColor(reaction)
    local colors = FACTION_BAR_COLORS
    local color = type(colors) == "table" and colors[reaction]
    if type(color) == "table" and type(color.r) == "number" then return { color.r, color.g, color.b } end
    return { 0, 0.6, 0.1 }
end

-- The watched faction: { name, current, max, reaction, standing, color, id }.
function Progress:Reputation()
    local name, reaction, low, high, value, id
    local data = C_Reputation and call(C_Reputation.GetWatchedFactionData)
    if type(data) == "table" and engine.CanAccessTable(data) then
        name, reaction, low, high, value, id = data.name, data.reaction, data.currentReactionThreshold,
            data.nextReactionThreshold, data.currentStanding, data.factionID
    else
        name, reaction, low, high, value, id = call(GetWatchedFactionInfo)
    end
    name = SafeString(name)
    if not name then return nil end
    reaction = SafeNumber(reaction, 4)
    low, high, value = SafeNumber(low, 0), SafeNumber(high, 0), SafeNumber(value, 0)
    local current, max = value - low, high - low
    -- The top standing has no next threshold: a full bar.
    if max <= 0 then current, max = 1, 1 end
    return {
        kind = "reputation", name = name, current = math.max(0, current), max = max, reaction = reaction,
        standing = standingLabel(reaction), color = reactionColor(reaction), id = SafeNumber(id),
    }
end

-- { current, max, level } where the client has honor levels.
function Progress:Honor()
    local current, max = SafeNumber(call(UnitHonor, "player")), SafeNumber(call(UnitHonorMax, "player"))
    if not current or not max or max <= 0 then return nil end
    return { kind = "honor", current = current, max = max, level = SafeNumber(call(UnitHonorLevel, "player"), 0) }
end

-- The faction a combat log line says reputation was gained with, or nil.
-- The pattern comes from the client's own localized string.
function Progress:FactionFromMessage(message)
    if IsSecret(message) or type(message) ~= "string" then return nil end
    local template = SafeString(FACTION_STANDING_INCREASED)
    if not template then return nil end
    local pattern = "^" .. template:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
        :gsub("%%s", "(.-)"):gsub("%%d", "[%%d,%%.]+") .. "$"
    local faction = message:match(pattern)
    return SafeString(faction)
end

-- Watches the named faction, as Blizzard's reputation panel does. True when found.
function Progress:WatchFaction(name)
    if type(name) ~= "string" then return false end
    local api = C_Reputation
    if type(api) == "table" and type(api.GetFactionDataByIndex) == "function" then
        for i = 1, SafeNumber(call(api.GetNumFactions), 0) do
            local data = call(api.GetFactionDataByIndex, i)
            if type(data) == "table" and engine.CanAccessTable(data) and data.name == name and not data.isHeader then
                if type(api.SetWatchedFactionByIndex) == "function" then
                    return pcall(api.SetWatchedFactionByIndex, i)
                end
                return false
            end
        end
        return false
    end
    if type(GetFactionInfo) == "function" and type(SetWatchedFactionIndex) == "function" then
        for i = 1, SafeNumber(call(GetNumFactions), 0) do
            local factionName, _, _, _, _, _, _, _, isHeader = call(GetFactionInfo, i)
            if factionName == name and not isHeader then return pcall(SetWatchedFactionIndex, i) end
        end
    end
    return false
end

-- Large numbers with the client's separators.
function Progress:Number(value)
    value = SafeNumber(value, 0)
    if type(BreakUpLargeNumbers) == "function" then
        local ok, text = pcall(BreakUpLargeNumbers, math.floor(value + 0.5))
        if ok and type(text) == "string" then return text end
    end
    return tostring(math.floor(value + 0.5))
end

-- Text for a reader's table: "percent", "value" (current / max), "both" or "remaining".
function Progress:Format(data, style)
    if not data then return "" end
    local percent = data.max > 0 and data.current / data.max * 100 or 0
    local pct = string.format("%.1f%%", percent)
    if style == "percent" then return pct end
    if style == "remaining" then return self:Number(data.max - data.current) .. " to go" end
    local values = self:Number(data.current) .. " / " .. self:Number(data.max)
    if style == "value" then return values end
    return values .. " (" .. pct .. ")"
end

-- The earned-experience colour: AuroUI's purple, or the player's class colour
-- (BAR-17, PNL-10). Rested and quest bands keep their own colours.
Progress.XP_COLOR = { 0.58, 0.25, 0.85 }
function Progress:XPColor(classColored)
    if classColored then
        local _, token = call(UnitClass, "player")
        local color = type(token) == "string" and not IsSecret(token) and RAID_CLASS_COLORS
            and RAID_CLASS_COLORS[token]
        if type(color) == "table" and type(color.r) == "number" then return { color.r, color.g, color.b } end
    end
    return self.XP_COLOR
end

-- A short white flash on a progress bar at a new level, fading over 0.6 s.
function Progress:Flash(texture)
    if type(texture) ~= "table" or type(texture.SetAlpha) ~= "function" then return end
    texture:SetAlpha(0.6)
    if not (C_Timer and C_Timer.After) then return end
    for step = 1, 6 do
        C_Timer.After(step * 0.1, function() texture:SetAlpha(math.max(0, 0.6 - step * 0.1)) end)
    end
end

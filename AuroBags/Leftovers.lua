-- AuroBags' finished quest marks (BAG-20): which items belong only to quests
-- this character has finished. A hint: nothing is sold or deleted for it.
--
-- The game names a quest only for items that start one. For the other quest
-- items AuroBags asks QuestieDB, the list Questie installs, through its
-- public API. Without Questie, or with the setting off, only the items that
-- start a quest are marked. An item counts as left over once every quest it
-- is for that this character can do is finished; any doubt means no mark.
local _, bags = ...
local engine = AuroEngine
local SafeNumber, IsSecret = engine.SafeNumber, engine.IsSecret

local QUEST_CLASS = 12
-- The QuestieDB contract this was written against; newer versions keep it.
local CONTRACT = 7
-- Quests read per step while the index is built, so no frame has to wait.
local STEP, INTERVAL = 100, 0.02

-- Finished quests --------------------------------------------------------------------------------

-- A quest that is in the log again or can be repeated is not finished, and
-- neither is one the client cannot answer for.
function bags.QuestFinished(questID)
    local log = rawget(_G, "C_QuestLog")
    questID = SafeNumber(questID)
    if not questID or type(log) ~= "table" then return false end
    local function answers(fn, wanted)
        if type(fn) ~= "function" then return false end
        local ok, value = pcall(fn, questID)
        return ok and not IsSecret(value) and value == wanted
    end
    return answers(C_QuestLog.IsQuestFlaggedCompleted, true) and answers(C_QuestLog.IsOnQuest, false)
        and answers(C_QuestLog.IsRepeatableQuest, false)
end

-- Questie's list ---------------------------------------------------------------------------------

function bags.HasQuestie() return type(rawget(_G, "GetLibQuestieDB")) == "function" end

-- lib is QuestieDB, or false when it cannot be used. index: item ID -> list
-- of quest IDs, once built.
local lib, index, building

local function giveUp(reason)
    lib, index, building = false, nil, nil
    engine.Log:Warn("AuroBags", "questie.failed", "Questie's quest list could not be read: " .. tostring(reason))
end

local function library()
    if lib ~= nil then return lib end
    if not bags.HasQuestie() then return nil end
    local ok, found, why = pcall(rawget(_G, "GetLibQuestieDB"), CONTRACT, "AuroBags", function(message)
        engine.Log:Warn("AuroBags", "questie.warning", tostring(message))
    end)
    if not ok or type(found) ~= "table" or type(found.Quest) ~= "table" then
        giveUp(not ok and found or why or "no quests in it")
    else
        lib = found
    end
    return lib
end

local function add(items, itemID, questID)
    itemID = SafeNumber(itemID)
    if not itemID or itemID <= 0 then return end
    local quests = items[itemID] or {}
    items[itemID] = quests
    if quests[#quests] ~= questID then quests[#quests + 1] = questID end
end

-- The items one quest hands you, asks for, or needs along the way.
local function readQuest(items, questID)
    local quest = lib.Quest
    add(items, quest.Get(questID, "sourceItemId"), questID)
    for _, itemID in pairs(quest.Get(questID, "requiredSourceItems") or {}) do add(items, itemID, questID) end
    local objectives = quest.Get(questID, "objectives")
    for _, objective in pairs(type(objectives) == "table" and objectives[3] or {}) do
        add(items, type(objective) == "table" and objective[1], questID)
    end
end

local function redraw()
    if not bags.active or not bags.window or not bags.window:IsShown() then return end
    -- A saved search or group may ask for finished items.
    if InCombatLockdown() then bags:UpdateSlots() else bags:Rebuild() end
end

local function step()
    local ok, problem = pcall(function()
        for _ = 1, STEP do
            local questID = building.quests[building.next]
            if not questID then
                index, building = building.items, nil
                return
            end
            readQuest(building.items, questID)
            building.next = building.next + 1
        end
    end)
    if not ok then giveUp(problem) end
    if building then return true end
    redraw()
    return false
end

-- The index, or nil while it is not there. The first look with the bags open
-- starts building it.
local function questieIndex()
    if index then return index end
    if not library() or not bags.window or not bags.window:IsShown() or bags.handle:IsTicking("questie") then
        return nil
    end
    if not building then
        local ok, quests = pcall(lib.Quest.GetAllIds)
        if not ok or type(quests) ~= "table" then
            giveUp(quests)
            return nil
        end
        building = { quests = quests, next = 1, items = {} }
    end
    bags.handle:Ticker("questie", INTERVAL, step)
    return nil
end

local function hasBit(mask, number) return math.floor(mask / 2 ^ (number - 1)) % 2 == 1 end

-- What Questie says about a quest for this character: "other" for one only
-- the other faction or another class can do, "repeat" or "once".
local kinds = {}
local function questKind(questID)
    if kinds[questID] then return kinds[questID] end
    local quest, kind = lib.Quest, "once"
    local races, classes = quest.Get(questID, "requiredRaces"), quest.Get(questID, "requiredClasses")
    local masks = type(lib.Enum) == "table" and lib.Enum.factionRaceMasks
    local faction = UnitFactionGroup("player")
    local _, _, classID = UnitClass("player")
    local enemy = faction == "Horde" and "Alliance" or faction == "Alliance" and "Horde" or nil
    if type(masks) == "table" and enemy and masks[enemy] and races == masks[enemy] then
        kind = "other"
    elseif type(classes) == "number" and classes > 0 and classID and not hasBit(classes, classID) then
        kind = "other"
    elseif (quest.Get(questID, "specialFlags") or 0) % 2 == 1 then
        kind = "repeat"
    end
    kinds[questID] = kind
    return kind
end

-- Whether Questie knows quests for an item and this character has finished
-- them: true, false when one is still open, or nil when it cannot say.
local function questieSays(itemID)
    local items = questieIndex()
    local quests = items and itemID and items[itemID]
    if not quests then return nil end
    local ok, result = pcall(function()
        local finished
        for _, questID in ipairs(quests) do
            local kind = questKind(questID)
            if kind ~= "other" then
                if kind == "repeat" or not bags.QuestFinished(questID) then return false end
                finished = true
            end
        end
        return finished
    end)
    if ok then return result end
    giveUp(result)
    return nil
end

-- The item in a slot -----------------------------------------------------------------------------

-- Why the item in a slot is left over: "starts" (it starts a finished quest),
-- "questie" (Questie lists it only for finished quests), or nil.
function bags.QuestLeftover(info, bag, slot)
    if not info or bag == nil or slot == nil then return nil end
    local quest, unknown = bags.QuestInfo(bag, slot)
    if unknown then return nil end
    local starts = quest and quest.questID and true or false
    if starts and not bags.QuestFinished(quest.questID) then return nil end
    local class = bags.ItemClass(info)
    if bags.db.questieList and (starts or quest or class and class.class == QUEST_CLASS) then
        local says = questieSays(SafeNumber(info.itemID))
        if says == false then return nil end
        if says and not starts then return "questie" end
    end
    return starts and "starts" or nil
end

-- The tooltip ------------------------------------------------------------------------------------

local WHY = {
    starts = "You have finished the quest this item starts.",
    questie = "You have finished every quest Questie lists for this item.",
}

-- A post-call, as the template sets the tooltip again and again while it shows.
local function onItem(tooltip)
    if not bags.active or not bags.db.questDoneMarks or type(tooltip) ~= "table" or not tooltip.GetOwner then return end
    local ok, owner = pcall(tooltip.GetOwner, tooltip)
    local part = ok and not IsSecret(owner) and owner and bags.parts[owner]
    local why = part and bags.QuestLeftover(part.info, part.bag, part.slot)
    if why then tooltip:AddLine(WHY[why], 0.2, 1, 0.2, true) end
end

-- Registers the post-call once; the client has no way to remove one, so it
-- stays and checks bags.active.
local installed
function bags:InstallTooltip()
    if installed ~= nil then return end
    local processor, enum = rawget(_G, "TooltipDataProcessor"), rawget(_G, "Enum")
    local types = type(enum) == "table" and enum.TooltipDataType
    installed = type(processor) == "table" and type(processor.AddTooltipPostCall) == "function"
        and type(types) == "table" and types.Item ~= nil
        and pcall(processor.AddTooltipPostCall, types.Item, onItem) == true
end

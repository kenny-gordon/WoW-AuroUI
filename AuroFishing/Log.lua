-- AuroFishing's catch log (FSH-07): what each fishing loot held, counted by
-- zone, account-wide, so `/auro fishing log` can say what a zone gives and how
-- often. Only fishing loot counts (IsFishingLoot, or a pole in hand where the
-- client lacks it). Restricted names and links are skipped, never guessed.
local _, fishing = ...
local engine = AuroEngine
local SafeNumber, SafeString = engine.SafeNumber, engine.SafeString

local MAX_ZONES = 200

local function zoneName()
    local maps = rawget(_G, "C_Map")
    if type(maps) == "table" and type(maps.GetBestMapForUnit) == "function" and type(maps.GetMapInfo) == "function" then
        local ok, mapID = pcall(maps.GetBestMapForUnit, "player")
        mapID = ok and SafeNumber(mapID) or nil
        if mapID then
            local got, info = pcall(maps.GetMapInfo, mapID)
            local name = got and type(info) == "table" and SafeString(info.name) or nil
            if name and name ~= "" then return name end
        end
    end
    local name = type(GetRealZoneText) == "function" and SafeString(GetRealZoneText()) or nil
    return name ~= "" and name or "Unknown"
end
fishing.ZoneName = zoneName

local function isFishingLoot()
    local fn = rawget(_G, "IsFishingLoot")
    if type(fn) == "function" then
        local ok, value = pcall(fn)
        if ok and type(value) == "boolean" then return value end
    end
    return fishing:PoleEquipped()
end

-- The items in the open loot window: { { id, name, count } }.
local function lootItems()
    local list = {}
    for slot = 1, SafeNumber(GetNumLootItems(), 0) do
        local link = type(GetLootSlotLink) == "function" and SafeString(GetLootSlotLink(slot)) or nil
        local id = link and tonumber(link:match("item:(%d+)"))
        if id then
            local name, quantity = nil, 1
            if type(GetLootSlotInfo) == "function" then
                local ok, _, lootName, lootQuantity = pcall(GetLootSlotInfo, slot)
                if ok then name, quantity = SafeString(lootName), SafeNumber(lootQuantity, 1) end
            end
            list[#list + 1] = { id = id, name = name or link:match("%[(.-)%]") or ("item " .. id), count = quantity }
        end
    end
    return list
end

-- Counts the open loot window if it is a catch. Called before auto-loot takes it.
function fishing:RecordCatch()
    if not (self.db and self.db.catchLog) or not isFishingLoot() then return false end
    local items = lootItems()
    if #items == 0 then return false end
    local log = self.log
    local zone = zoneName()
    local entry = log.zones[zone]
    if not entry then
        local count = 0
        for _ in pairs(log.zones) do count = count + 1 end
        if count >= MAX_ZONES then return false end
        entry = { catches = 0, items = {} }
        log.zones[zone] = entry
    end
    entry.catches = entry.catches + 1
    for _, item in ipairs(items) do
        local known = entry.items[item.id]
        if not known then
            known = { name = item.name, count = 0 }
            entry.items[item.id] = known
        end
        known.name = item.name
        known.count = known.count + item.count
    end
    self.session = (self.session or 0) + 1
    return true
end

-- Lines describing one zone's catches, most common first.
function fishing:LogLines(zone)
    local entry = self.log.zones[zone]
    if not entry or entry.catches == 0 then return { "No catches logged in " .. zone .. " yet." } end
    local list = {}
    for id, item in pairs(entry.items) do list[#list + 1] = { id = id, name = item.name, count = item.count } end
    table.sort(list, function(a, b)
        if a.count == b.count then return a.id < b.id end
        return a.count > b.count
    end)
    local lines = { zone .. ": " .. entry.catches .. (entry.catches == 1 and " catch." or " catches.") }
    for i = 1, math.min(#list, 8) do
        local item = list[i]
        lines[#lines + 1] = string.format("  %s x%d (%d%%)", item.name, item.count,
            math.floor(item.count * 100 / entry.catches + 0.5))
    end
    return lines
end

-- Every zone with catches, most catches first.
function fishing:LogZones()
    local list = {}
    for zone, entry in pairs(self.log.zones) do list[#list + 1] = { zone = zone, catches = entry.catches } end
    table.sort(list, function(a, b)
        if a.catches == b.catches then return a.zone < b.zone end
        return a.catches > b.catches
    end)
    return list
end

function fishing:ClearLog()
    self.log.zones = {}
    self.session = 0
end

-- Keeps only well-formed zone entries.
function fishing.RepairLog(log)
    if type(log.zones) ~= "table" then log.zones = {} end
    for zone, entry in pairs(log.zones) do
        if type(zone) ~= "string" or type(entry) ~= "table" or type(entry.catches) ~= "number"
            or type(entry.items) ~= "table" then
            log.zones[zone] = nil
        else
            for id, item in pairs(entry.items) do
                if type(id) ~= "number" or type(item) ~= "table" or type(item.count) ~= "number"
                    or type(item.name) ~= "string" then
                    entry.items[id] = nil
                end
            end
        end
    end
end

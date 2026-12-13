-- AuroTips: guild rank and equipped item level on player tooltips, and the
-- item level on gear (EverTips' design). Other players' item levels need an
-- inspect: AuroTips asks only out of combat, never while Blizzard's inspect
-- window is open, at most once every 1.5 seconds, and keeps each result for
-- ten minutes. The line is added when the result arrives. Restricted values
-- are left out, never guessed.
local _, tips = ...
local engine = AuroEngine
local IsSecret, SafeNumber, SafeString = engine.IsSecret, engine.SafeNumber, engine.SafeString

local CACHE_SECONDS = 600
local INSPECT_GAP = 1.5
tips.INSPECT_GAP, tips.INSPECT_CACHE = INSPECT_GAP, CACHE_SECONDS
local cache = {}            -- guid -> { level, time }
local pending               -- { guid, unit, time }
local lastRequest = -math.huge

local function now() return GetTime and GetTime() or 0 end

local function isPlayer(unit)
    local ok, value = pcall(UnitIsPlayer, unit)
    return ok and not IsSecret(value) and value == true
end

local function guidOf(unit)
    if type(UnitGUID) ~= "function" then return end
    local ok, guid = pcall(UnitGUID, unit)
    return ok and SafeString(guid) or nil
end

-- Guild rank -----------------------------------------------------------------------------------

function tips:AddGuildRank(tt, unit)
    if not (self.db.showGuildRank and unit and type(GetGuildInfo) == "function" and isPlayer(unit)) then
        return false
    end
    local ok, guild, rank = pcall(GetGuildInfo, unit)
    guild, rank = ok and SafeString(guild), ok and SafeString(rank)
    if not (guild and rank) then return false end
    return self:AddOnce(tt, "guildRank", self:Muted((_G.RANK or "Rank") .. ":") .. " " .. rank) and true or false
end

-- Item level -----------------------------------------------------------------------------------

local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17 }
if _G.INVSLOT_RANGED and _G.INVSLOT_RANGED ~= 16 and _G.INVSLOT_RANGED ~= 17 then
    SLOTS[#SLOTS + 1] = _G.INVSLOT_RANGED
end
local MAIN, OFF = _G.INVSLOT_MAINHAND or 16, _G.INVSLOT_OFFHAND or 17
local TWO_HAND = { INVTYPE_2HWEAPON = true, INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true }

local function itemLevel(item)
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        local ok, level = pcall(C_Item.GetDetailedItemLevelInfo, item)
        if ok and SafeNumber(level) then return level end
    end
    if GetItemInfo then
        local ok, _, _, _, level = pcall(GetItemInfo, item)
        if ok then return SafeNumber(level) end
    end
end

local function equipLoc(item)
    if C_Item and C_Item.GetItemInfoInstant then
        local ok, _, _, _, loc = pcall(C_Item.GetItemInfoInstant, item)
        if ok and SafeString(loc) then return loc end
    end
    if not GetItemInfo then return nil end
    local ok, _, _, _, _, _, _, _, _, loc = pcall(GetItemInfo, item)
    return ok and SafeString(loc) or nil
end

-- The average over every gear slot, as the character sheet counts it: an
-- empty slot counts as zero and a two-handed weapon fills the off hand. Nil
-- while an equipped item is still uncached, so a partial average never shows.
function tips.AverageItemLevel(unit)
    if type(GetInventoryItemLink) ~= "function" then return nil end
    local total, count, mainLevel, mainTwoHand, offEmpty = 0, 0, nil, false, true
    for _, slot in ipairs(SLOTS) do
        count = count + 1
        local okLink, link = pcall(GetInventoryItemLink, unit, slot)
        link = okLink and SafeString(link)
        if link then
            local level = itemLevel(link)
            if not level then return nil end
            total = total + level
            if slot == MAIN then mainLevel, mainTwoHand = level, TWO_HAND[equipLoc(link) or ""] or false end
            if slot == OFF then offEmpty = false end
        elseif type(GetInventoryItemID) == "function" then
            local okID, id = pcall(GetInventoryItemID, unit, slot)
            if okID and SafeNumber(id) then return nil end
        end
    end
    if mainLevel and mainTwoHand and offEmpty then total = total + mainLevel end
    if total <= 0 then return nil end
    return math.floor(total / count + 0.5)
end

-- The player's own: the client's equipped average when it has one.
local function ownLevel()
    if type(GetAverageItemLevel) == "function" then
        local ok, overall, equipped = pcall(GetAverageItemLevel)
        local level = ok and (SafeNumber(equipped) or SafeNumber(overall))
        if level and level > 0 then return math.floor(level + 0.5) end
    end
    return tips.AverageItemLevel("player")
end

local function inspectWindowOpen()
    local frame = _G.InspectFrame
    return type(frame) == "table" and frame.IsShown ~= nil and frame:IsShown() == true
end

local function canRequest(unit)
    if InCombatLockdown() or inspectWindowOpen() then return false end
    if type(NotifyInspect) ~= "function" or type(CanInspect) ~= "function" then return false end
    if now() - lastRequest < INSPECT_GAP then return false end
    local ok, can = pcall(CanInspect, unit, false)
    if not ok or IsSecret(can) or not can then return false end
    if type(CheckInteractDistance) == "function" then
        local okRange, near = pcall(CheckInteractDistance, unit, 1)
        if okRange and not IsSecret(near) and near == false then return false end
    end
    return true
end

local function levelText(level)
    return tips:Muted((_G.STAT_AVERAGE_ITEM_LEVEL or "Item level") .. ":") .. " " .. level
end

function tips:AddItemLevel(tt, unit)
    if not (self.db.showItemLevel and unit and isPlayer(unit)) then return false end
    local guid = guidOf(unit)
    if not guid then return false end
    local level
    local okMe, isMe = pcall(UnitIsUnit, unit, "player")
    if okMe and not IsSecret(isMe) and isMe then
        level = ownLevel()
    else
        local entry = cache[guid]
        if entry and now() - entry.time < CACHE_SECONDS then
            level = entry.level
        elseif canRequest(unit) then
            lastRequest = now()
            pending = { guid = guid, unit = unit, time = now() }
            if not pcall(NotifyInspect, unit) then pending = nil end
        end
    end
    if not level then return false end
    return self:AddOnce(tt, "itemLevel", levelText(level)) and true or false
end

local function clearInspect()
    if type(ClearInspectPlayer) == "function" and not inspectWindowOpen() then pcall(ClearInspectPlayer) end
end

-- Results arrive later: the line is added if the tooltip still shows that player.
function tips:OnInspectReady(guid)
    guid = SafeString(guid)
    if not (pending and guid and guid == pending.guid) then return end
    local unit = pending.unit
    pending = nil
    if guidOf(unit) ~= guid then return clearInspect() end
    local level = self.AverageItemLevel(unit)
    clearInspect()
    if not level then return end
    cache[guid] = { level = level, time = now() }
    local tt = GameTooltip
    if not (self:ContentActive(tt) and self.db.showItemLevel and tt:IsShown()) then return end
    local shown = self:GetTooltipUnit(tt)
    if shown and guidOf(shown) == guid and self:AddOnce(tt, "itemLevel", levelText(level)) then
        self:Relayout(tt)
    end
end

function tips:ClearInspectCache()
    cache, pending, lastRequest = {}, nil, -math.huge
end

-- Single items: gear slots only. Shirts, tabards, bags and ammo have no
-- meaningful level.
local NO_LEVEL = { INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true,
    INVTYPE_AMMO = true, INVTYPE_NON_EQUIP = true, INVTYPE_NON_EQUIP_IGNORE = true }

-- The client may print an "Item Level N" line already: never a second one.
local function hasNativeLevel(tt)
    local format = SafeString(_G.ITEM_LEVEL)
    local name = tt.GetName and tt:GetName()
    if not (format and name and type(tt.NumLines) == "function") then return false end
    local pattern = "^" .. format:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0"):gsub("%%d", "%%d+")
    for i = 1, SafeNumber(tt:NumLines(), 0) do
        local line = _G[name .. "TextLeft" .. i]
        local text = line and line.GetText and SafeString(line:GetText())
        if text and text:find(pattern) then return true end
    end
    return false
end

function tips:AddItemLevelToItem(tt, item)
    if not (self.db.showItemItemLevel and item) then return false end
    local loc = equipLoc(item)
    if not loc or NO_LEVEL[loc] or hasNativeLevel(tt) then return false end
    local level = itemLevel(item)
    if not level or level <= 0 then return false end
    return self:AddOnce(tt, "itemLevel", levelText(math.floor(level + 0.5))) and true or false
end

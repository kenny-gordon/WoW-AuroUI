-- AuroFishing's gear and sound (FSH-05, FSH-06).
--
-- Fishing gear: `/auro fishing gear save` remembers what you wear now (pole,
-- hat, gloves, boots...) for this character. `/auro fishing gear` puts it on
-- and remembers what it replaced; the same command swaps back. Only out of
-- combat, since the game refuses to change weapons in combat.
--
-- Louder splashes: while Fishing is channelled, effects are turned up and
-- music and ambience down, so the bobber's splash is easy to hear. The
-- player's own levels come back a little after the last cast, in combat, when
-- the pole comes off and when the module turns off. They are kept in the
-- character's saved data until then, so a /reload mid-cast still puts them
-- back.
local _, fishing = ...
local engine = AuroEngine
local Data = fishing.Data
local IsSecret, SafeNumber, SafeString = engine.IsSecret, engine.SafeNumber, engine.SafeString

-- Head to tabard (1-19), skipping the shirt (4) and the ranged/ammo slots,
-- which a fishing outfit never needs. The main hand comes before the off hand,
-- so a two-handed pole is swapped back first.
fishing.GEAR_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17 }
local SOUND_RESTORE = 20

local function api(name)
    local items = rawget(_G, "C_Item")
    local fn = type(items) == "table" and items[name]
    if type(fn) == "function" then return fn end
    fn = rawget(_G, name)
    if type(fn) == "function" then return fn end
end

local function wornLink(slot)
    if type(GetInventoryItemLink) ~= "function" then return nil end
    local ok, link = pcall(GetInventoryItemLink, "player", slot)
    return ok and SafeString(link) or nil
end

-- The item ID inside a link, so a re-enchanted or re-gemmed item still counts.
local function itemID(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function wornNow()
    local worn = {}
    for _, slot in ipairs(fishing.GEAR_SLOTS) do worn[slot] = wornLink(slot) end
    return worn
end

-- Whether you carry an item, worn or in the bags; true when the client can't say.
local function carried(id)
    local count = api("GetItemCount")
    if not count then return true end
    local ok, value = pcall(count, id)
    value = ok and SafeNumber(value) or nil
    return value == nil or value > 0
end

-- Equips each item of set that is not already worn. Returns how many were put
-- on and how many could not be. The game says nothing about an item that isn't
-- in the bags, so that is looked up first.
local function equip(set)
    local put = api("EquipItemByName")
    local changed, missing = 0, 0
    if not put then return 0, 0 end
    for _, slot in ipairs(fishing.GEAR_SLOTS) do
        local link = set[slot]
        if type(link) == "string" and itemID(wornLink(slot)) ~= itemID(link) then
            local ok = carried(itemID(link)) and pcall(put, link, slot)
            if ok then changed = changed + 1 else missing = missing + 1 end
        end
    end
    return changed, missing
end

function fishing:Gear()
    local char = self.char
    return char and char.gear or {}
end

function fishing:HasGear()
    return next(self:Gear()) ~= nil
end

-- True while the fishing outfit is on (what it replaced is remembered).
function fishing:WearingGear()
    return self.char ~= nil and self.char.swapped ~= nil
end

function fishing:SaveGear()
    if not self:PoleEquipped() then return nil, "Equip your fishing pole first, then save the gear you fish in." end
    local worn = wornNow()
    self.char.gear = worn
    self.char.swapped = nil
    local count = 0
    for _ in pairs(worn) do count = count + 1 end
    return count
end

-- Puts the fishing outfit on, or takes it off again. Returns a line to say.
function fishing:SwapGear()
    if InCombatLockdown() then return "Gear can't be changed in combat." end
    if not self:HasGear() then
        return "No fishing gear saved yet: wear it and use /auro fishing gear save."
    end
    local char = self.char
    if char.swapped then
        local back = char.swapped
        char.swapped = nil
        local changed, missing = equip(back)
        self:RestoreSound()
        return "Your usual gear is back on (" .. changed .. " items)."
            .. (missing > 0 and (" " .. missing .. " could not be found in your bags.") or "")
    end
    char.swapped = wornNow()
    local changed, missing = equip(char.gear)
    return "Fishing gear on (" .. changed .. " items). /auro fishing gear again swaps back."
        .. (missing > 0 and (" " .. missing .. " could not be found in your bags.") or "")
end

-- Sound --------------------------------------------------------------------------------------

fishing.SOUND_CVARS = { "Sound_SFXVolume", "Sound_MusicVolume", "Sound_AmbienceVolume", "Sound_EnableSFX" }

local function cvar(name)
    local cvars = rawget(_G, "C_CVar")
    local fn = type(cvars) == "table" and cvars[name]
    if type(fn) == "function" then return fn end
    fn = rawget(_G, name)
    if type(fn) == "function" then return fn end
end

local function getCVar(name)
    local get = cvar("GetCVar")
    if not get then return nil end
    local ok, value = pcall(get, name)
    if not ok or IsSecret(value) or value == nil then return nil end
    return tostring(value)
end

local function setCVar(name, value)
    local set = cvar("SetCVar")
    return set ~= nil and pcall(set, name, tostring(value)) == true
end

function fishing:SoundBoosted()
    return self.char ~= nil and self.char.sound ~= nil
end

function fishing:BoostSound()
    if not (self.db and self.db.loudSplash) or InCombatLockdown() then return end
    local char = self.char
    if not char.sound then
        local saved = {}
        for _, name in ipairs(fishing.SOUND_CVARS) do saved[name] = getCVar(name) end
        if next(saved) == nil then return end
        char.sound = saved
    end
    setCVar("Sound_EnableSFX", 1)
    setCVar("Sound_SFXVolume", self.db.splashVolume)
    if self.db.quietOthers then
        setCVar("Sound_MusicVolume", 0)
        setCVar("Sound_AmbienceVolume", 0)
    end
end

function fishing:RestoreSound()
    local char = self.char
    self.soundToken = (self.soundToken or 0) + 1
    local saved = char and char.sound
    if not saved then return end
    char.sound = nil
    for _, name in ipairs(fishing.SOUND_CVARS) do
        if type(saved[name]) == "string" then setCVar(name, saved[name]) end
    end
end

-- The spell ID of a channel that just started: is it Fishing?
function fishing.IsFishingSpell(spellID)
    spellID = SafeNumber(spellID)
    if not spellID then return false end
    for _, id in ipairs(Data.SPELLS) do
        if id == spellID then return true end
    end
    return false
end

function fishing:OnChannel(event, spellID)
    if event == "UNIT_SPELLCAST_CHANNEL_START" then
        if not fishing.IsFishingSpell(spellID) then return end
        self.casting = true
        self.soundToken = (self.soundToken or 0) + 1
        self:BoostSound()
    elseif self.casting then
        self.casting = false
        if self:SoundBoosted() then
            local token = self.soundToken
            self.handle:After(SOUND_RESTORE, function()
                if token == self.soundToken and not self.casting then self:RestoreSound() end
            end)
        end
    end
end

fishing.SOUND_RESTORE = SOUND_RESTORE

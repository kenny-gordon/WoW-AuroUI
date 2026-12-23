-- AuroBags' upgrade marks (BAG-15).
--
-- Upgrade marks: a green arrow on gear with a higher item level than what you
-- wear in that slot (the lower of two rings, trinkets or one-handers). Only
-- gear you can wear counts: your level is high enough, armor is your class's
-- type or lighter, a weapon matches the kind you hold in that hand, and it is
-- not junk. Armor lighter than the piece you wear, or gear that only loses
-- stats against it, gets no arrow either. Beyond that it goes by item level;
-- it doesn't weigh one stat against another.
local _, bags = ...
local engine = AuroEngine
local SafeNumber, SafeString, IsSecret = engine.SafeNumber, engine.SafeString, engine.IsSecret

-- Upgrades ---------------------------------------------------------------------------------------

-- Equip slots by inventory type; a list means "the lower of these".
bags.EQUIP_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
    INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
    INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 },
    INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 },
    INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
    INVTYPE_RELIC = { 18 },
}

-- The heaviest armor each class wears: 1 cloth, 2 leather, 3 mail, 4 plate;
-- { before 40, from 40 }.
bags.ARMOR = {
    WARRIOR = { 3, 4 }, PALADIN = { 3, 4 }, DEATHKNIGHT = { 4, 4 }, HUNTER = { 2, 3 }, SHAMAN = { 2, 3 },
    ROGUE = { 2, 2 }, DRUID = { 2, 2 }, MONK = { 2, 2 }, DEMONHUNTER = { 2, 2 }, EVOKER = { 3, 3 },
    MAGE = { 1, 1 }, PRIEST = { 1, 1 }, WARLOCK = { 1, 1 },
}
local ARMOR_CLASS, WEAPON_CLASS, CLOAK = 4, 2, "INVTYPE_CLOAK"

local function playerLevel()
    local get = rawget(_G, "UnitLevel")
    return type(get) == "function" and SafeNumber(get("player")) or nil
end

local function playerClass()
    local get = rawget(_G, "UnitClass")
    if type(get) ~= "function" then return nil end
    local _, token = get("player")
    return SafeString(token)
end

local worn = {}
function bags.ForgetWorn() worn = {} end

-- The item worn in slot: { link, level, class, subclass, equipLoc }, false when empty, nil when unreadable.
local function wornIn(slot)
    local cached = worn[slot]
    if cached ~= nil then return cached end
    local getLink = rawget(_G, "GetInventoryItemLink")
    if type(getLink) ~= "function" then return nil end
    local ok, link = pcall(getLink, "player", slot)
    if not ok or IsSecret(link) then return nil end
    if link == nil then
        worn[slot] = false
        return false
    end
    local itemID = tonumber(tostring(link):match("item:(%d+)"))
    local info = { hyperlink = link, itemID = itemID, quality = 2 }
    local level = bags.ItemLevel(info)
    local class = bags.ItemClass(info)
    if not level or not class then return nil end
    worn[slot] = { link = link, level = level, class = class.class, subclass = class.subclass, equipLoc = class.equipLoc }
    return worn[slot]
end

local function levelAllows(info)
    local get = rawget(_G, "C_Item")
    get = type(get) == "table" and get.GetItemInfo
    if type(get) ~= "function" then return true end
    local ok, _, _, _, _, minLevel = pcall(get, info.hyperlink)
    minLevel = ok and SafeNumber(minLevel) or nil
    local level = playerLevel()
    if not minLevel or not level then return true end
    return level >= minLevel
end

-- 1 cloth, 2 leather, 3 mail, 4 plate; nil for anything else, cloaks included.
local function armorType(class)
    if class.class ~= ARMOR_CLASS or class.equipLoc == CLOAK or class.subclass < 1 or class.subclass > 4 then
        return nil
    end
    return class.subclass
end

local function armorAllows(class)
    if not armorType(class) then return true end
    local token = playerClass()
    local limits = token and bags.ARMOR[token]
    if not limits then return false end
    local level = playerLevel() or 1
    return class.subclass <= limits[level >= 40 and 2 or 1]
end

local function lighterArmor(class, item)
    local new, old = armorType(class), armorType(item)
    return new ~= nil and old ~= nil and new < old
end

-- An item's stats (armor and weapon damage included), or nil when unreadable or
-- when it lists none: its worth may be in an effect.
local function itemStats(link)
    local get = rawget(_G, "C_Item")
    get = type(get) == "table" and get.GetItemStats
    if type(get) ~= "function" then return nil end
    local ok, stats = pcall(get, link)
    if not ok or IsSecret(stats) or type(stats) ~= "table" or next(stats) == nil then return nil end
    return stats
end

-- Whether the new item loses stats against the old one and gains none.
local function onlyLoses(newLink, oldLink)
    local new, old = itemStats(newLink), itemStats(oldLink)
    if not new or not old then return false end
    for stat, value in pairs(new) do
        value = SafeNumber(value)
        if not value or value > SafeNumber(old[stat], 0) then return false end
    end
    for stat, value in pairs(old) do
        if SafeNumber(value, 0) > SafeNumber(new[stat], 0) then return true end
    end
    return false
end

-- The item level gained over the worn item, or nil when it is no upgrade.
function bags.UpgradeOver(info)
    if not info or bags:IsJunk(info) then return nil end
    local class = bags.ItemClass(info)
    local slots = class and bags.EQUIP_SLOTS[class.equipLoc]
    if not slots then return nil end
    local level = bags.ItemLevel(info)
    if not level or not armorAllows(class) or not levelAllows(info) then return nil end
    local lowest, replaced
    local main = wornIn(16)
    local twoHanded = main and main.equipLoc == "INVTYPE_2HWEAPON"
    for _, slot in ipairs(slots) do
        local item = wornIn(slot)
        -- With a two-hander, the empty off hand is not a free slot.
        if slot == 17 and item == false and twoHanded then item = nil end
        if item == nil then return nil end
        -- A weapon only against the same kind of weapon in that hand.
        if class.class == WEAPON_CLASS and item and (item.class ~= WEAPON_CLASS or item.subclass ~= class.subclass) then
            item = nil
        end
        local compare = item and item.level or (item == false and 0) or nil
        if compare and (not lowest or compare < lowest) then lowest, replaced = compare, item end
    end
    if not lowest or level <= lowest then return nil end
    if replaced and (lighterArmor(class, replaced) or onlyLoses(info.hyperlink, replaced.link)) then return nil end
    return level - lowest
end

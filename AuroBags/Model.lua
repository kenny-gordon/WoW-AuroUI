-- AuroBags' bag model (BAG-01, BAG-05): which containers are the player's
-- bags on this client, what kind each one is, one read of every slot, and
-- what an item is (class, name, level, quest state, junk). Reads only:
-- nothing here changes the bags.
--
-- Forever's indices (BagIndexConstants): keyring -1, backpack 0, bags 1-4,
-- a reagent bag 5 where the client has one (NUM_TOTAL_EQUIPPED_BAG_SLOTS);
-- the bank tabs (6 and up) belong to Blizzard's bank (review decision 1).
local _, bags = ...
local engine = AuroEngine
local SafeNumber, IsSecret = engine.SafeNumber, engine.IsSecret

local band = (bit and bit.band) or function(a, b)
    local result, place = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then result = result + place end
        a, b, place = math.floor(a / 2), math.floor(b / 2), place * 2
    end
    return result
end

local function container() return rawget(_G, "C_Container") or {} end

local function equippedCount()
    local constants = rawget(_G, "Constants")
    local inventory = type(constants) == "table" and constants.InventoryConstants
    local n = rawget(_G, "NUM_TOTAL_EQUIPPED_BAG_SLOTS") or rawget(_G, "NUM_BAG_SLOTS")
        or (type(inventory) == "table" and inventory.NumBagSlots) or 4
    return SafeNumber(tonumber(n), 4)
end

-- The backpack and every equipped bag slot; never the bank.
bags.BAGS = {}
for bag = 0, equippedCount() do bags.BAGS[#bags.BAGS + 1] = bag end
local enum = rawget(_G, "Enum")
bags.KEYRING = rawget(_G, "KEYRING_CONTAINER")
    or (type(enum) == "table" and type(enum.BagIndex) == "table" and enum.BagIndex.Keyring) or nil

-- bagFamily bits from GetContainerNumFreeSlots, most specific first. Colors
-- are gameplay colors, not skin roles: they mean the bag's kind.
local KINDS = {
    { bits = 0x0001, kind = "ammo", label = "Quiver", mark = "A", color = { 0.80, 0.62, 0.36 } },
    { bits = 0x0002, kind = "ammo", label = "Ammo pouch", mark = "A", color = { 0.80, 0.62, 0.36 } },
    { bits = 0x0004, kind = "soul", label = "Soul bag", mark = "S", color = { 0.62, 0.32, 0.86 } },
    { bits = 0x0020, kind = "herb", label = "Herb bag", mark = "H", color = { 0.30, 0.78, 0.32 } },
    { bits = 0x0040, kind = "enchanting", label = "Enchanting bag", mark = "E", color = { 0.36, 0.52, 1.00 } },
    { bits = 0x0800, kind = "reagent", label = "Reagent bag", mark = "R", color = { 0.28, 0.74, 0.74 } },
}
local PROFESSION = { kind = "profession", label = "Profession bag", mark = "P", color = { 0.86, 0.72, 0.30 } }
local KEYRING_KIND = { kind = "keyring", label = "Keyring", mark = "K", color = { 0.75, 0.75, 0.75 } }
bags.KINDS = KINDS

-- The client can report family 0 for a special bag, so the bag itself is
-- asked too: Blizzard knows the reagent bag by its slot, and the other bags
-- by their item class (quivers) or container subclass.
local REAGENT_BAG = type(enum) == "table" and type(enum.BagIndex) == "table" and enum.BagIndex.ReagentBag or 5
local CONTAINER_CLASS, QUIVER_CLASS = 1, 11
local AMMO, SOUL, HERB, ENCHANTING, REAGENT = KINDS[1], KINDS[3], KINDS[4], KINDS[5], KINDS[6]
local function profession(label)
    return { kind = "profession", label = label, mark = PROFESSION.mark, color = PROFESSION.color }
end
local SUBCLASS_KINDS = {
    [1] = SOUL, [2] = HERB, [3] = ENCHANTING, [4] = profession("Engineering bag"), [5] = profession("Gem bag"),
    [6] = profession("Mining bag"), [7] = profession("Leatherworking bag"), [8] = profession("Inscription bag"),
    [9] = profession("Tackle box"), [10] = profession("Cooking bag"), [11] = REAGENT,
}

local function call(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

function bags.SlotCount(bag)
    local ok, n = call(container().GetContainerNumSlots, bag)
    return ok and SafeNumber(n, 0) or 0
end

-- Free slots and the bag family, or 0 and 0.
function bags.FreeIn(bag)
    local ok, free, family = call(container().GetContainerNumFreeSlots, bag)
    if not ok then return 0, 0 end
    return SafeNumber(free, 0), SafeNumber(family, 0)
end

-- The kind the equipped bag's own item says it is, or nil.
local function kindOfBagItem(bag)
    local inventory = bags.InventorySlot(bag)
    if not inventory then return nil end
    local ok, itemID = call(rawget(_G, "GetInventoryItemID"), "player", inventory)
    itemID = ok and SafeNumber(itemID) or nil
    local class = itemID and bags.ItemClass({ itemID = itemID })
    if class and class.class == QUIVER_CLASS then return AMMO end
    if class and class.class == CONTAINER_CLASS and SUBCLASS_KINDS[class.subclass] then
        return SUBCLASS_KINDS[class.subclass]
    end
    local okBag, special = call(rawget(_G, "IsInventoryItemProfessionBag"), "player", inventory)
    return okBag and not IsSecret(special) and special == true and PROFESSION or nil
end

-- nil for a general-purpose bag, else its kind.
function bags.BagKind(bag)
    if bags.KEYRING ~= nil and bag == bags.KEYRING then return KEYRING_KIND end
    if bag == 0 then return nil end
    local _, family = bags.FreeIn(bag)
    if family > 0 then
        for _, entry in ipairs(KINDS) do
            if band(family, entry.bits) ~= 0 then return entry end
        end
    end
    if bag == REAGENT_BAG then return REAGENT end
    local kind = kindOfBagItem(bag)
    return kind or (family > 0 and PROFESSION) or nil
end

function bags.HasKeyring()
    return bags.KEYRING ~= nil and bags.SlotCount(bags.KEYRING) > 0
end

-- The containers the window shows, in order.
function bags.Containers(showKeyring)
    local list = {}
    for _, bag in ipairs(bags.BAGS) do list[#list + 1] = bag end
    if showKeyring and bags.HasKeyring() then list[#list + 1] = bags.KEYRING end
    return list
end

-- A slot's item info: info, readable. A nil info that is readable is an
-- empty slot; restricted or unreadable info is never shown as an item.
function bags.ItemInfo(bag, slot)
    local ok, info = call(container().GetContainerItemInfo, bag, slot)
    if not ok or IsSecret(info) then return nil, false end
    if info == nil then return nil, true end
    if type(info) ~= "table" or IsSecret(info.iconFileID) or not info.iconFileID then return nil, false end
    return info, SafeNumber(info.itemID) ~= nil
end

-- One read of every slot: records { bag, slot, info, kind } in bag order,
-- and free/total counts for general-purpose bags.
function bags.Scan(containers)
    local scan = { records = {}, free = 0, total = 0 }
    for _, bag in ipairs(containers) do
        local n, kind = bags.SlotCount(bag), bags.BagKind(bag)
        local free = 0
        for slot = 1, n do
            local info = bags.ItemInfo(bag, slot)
            scan.records[#scan.records + 1] = { bag = bag, slot = slot, info = info, kind = kind }
            if not info then free = free + 1 end
        end
        if not kind then scan.free, scan.total = scan.free + free, scan.total + n end
    end
    return scan
end

-- General-purpose free and total slots, and free special slots.
function bags.FreeSlots()
    local free, total, special = 0, 0, 0
    for _, bag in ipairs(bags.BAGS) do
        local n = bags.SlotCount(bag)
        if n > 0 then
            local open = bags.FreeIn(bag)
            if bags.BagKind(bag) then
                special = special + open
            else
                free, total = free + open, total + n
            end
        end
    end
    return free, total, special
end

function bags.BagName(bag)
    if bag == 0 then return rawget(_G, "BACKPACK_TOOLTIP") or "Backpack" end
    if bags.KEYRING ~= nil and bag == bags.KEYRING then return rawget(_G, "KEYRING") or "Keyring" end
    local ok, name = call(container().GetBagName or rawget(_G, "GetBagName"), bag)
    return (ok and type(name) == "string" and not IsSecret(name) and name) or ("Bag " .. bag)
end

function bags.InventorySlot(bag)
    if bag == 0 or (bags.KEYRING ~= nil and bag == bags.KEYRING) then return nil end
    local ok, id = call(container().ContainerIDToInventoryID or rawget(_G, "ContainerIDToInventoryID"), bag)
    return ok and SafeNumber(id) or nil
end

-- The equipped bag's own picture, or nil.
function bags.BagIcon(bag)
    local inventory = bags.InventorySlot(bag)
    if not inventory then return nil end
    local ok, icon = call(rawget(_G, "GetInventoryItemTexture"), "player", inventory)
    return ok and not IsSecret(icon) and icon or nil
end

-- Items ------------------------------------------------------------------------------------------

-- Forever has these on C_Item only (no globals in its UI source).
local function itemAPI(name)
    local items = rawget(_G, "C_Item")
    return type(items) == "table" and items[name] or nil
end

-- Class, subclass and equip slot, read once per item ID without a server
-- query; nil when the client cannot read the item yet.
local classes = {}
function bags.ItemClass(info)
    local itemID = info and SafeNumber(info.itemID)
    if not itemID then return nil end
    local cached = classes[itemID]
    if cached ~= nil then return cached or nil end
    local ok, _, _, _, equipLoc, _, classID, subclassID = call(itemAPI("GetItemInfoInstant"), itemID)
    classID = ok and SafeNumber(classID) or nil
    if not classID then return nil end
    cached = { class = classID, subclass = SafeNumber(subclassID, 0),
        equipLoc = type(equipLoc) == "string" and equipLoc or "" }
    classes[itemID] = cached
    return cached
end

-- Food and drink: the consumable subclass, or an item whose use is the
-- game's own Food or Drink spell, for items the client files elsewhere.
local CONSUMABLE, FOOD_SUBCLASS = 0, 5
local FOOD_SPELLS = { 433, 430 }
function bags.IsFood(info)
    local class = bags.ItemClass(info)
    if not class or class.class ~= CONSUMABLE then return false end
    if class.subclass == FOOD_SUBCLASS then return true end
    local ok, use = call(itemAPI("GetItemSpell"), SafeNumber(info.itemID))
    if not ok or type(use) ~= "string" or IsSecret(use) then return false end
    for _, id in ipairs(FOOD_SPELLS) do
        local okName, name = call(C_Spell and C_Spell.GetSpellName, id)
        if okName and not IsSecret(name) and name == use then return true end
    end
    return false
end

-- The item's name without a server query: the slot info or the link text.
function bags.ItemName(info)
    if not info then return "" end
    local name = info.itemName
    if type(name) == "string" and not IsSecret(name) then return name end
    local link = info.hyperlink
    if type(link) == "string" and not IsSecret(link) then return link:match("|h%[(.-)%]|h") or "" end
    return ""
end

-- Item level of weapons and armor, cached per link. A miss means the item
-- is still loading: GET_ITEM_INFO_RECEIVED redraws once it arrives.
local GEAR = { [2] = true, [4] = true }
local NO_LEVEL = { INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true }
local levels = {}
function bags.ItemLevel(info)
    local link = info and info.hyperlink
    if type(link) ~= "string" or IsSecret(link) then return nil end
    local cached = levels[link]
    if cached ~= nil then return cached or nil end
    local class = bags.ItemClass(info)
    if not class or not GEAR[class.class] or class.equipLoc == "" or NO_LEVEL[class.equipLoc] then
        levels[link] = false
        return nil
    end
    local ok, level = call(itemAPI("GetDetailedItemLevelInfo"), link)
    level = ok and SafeNumber(level) or nil
    if not level then
        local okInfo, _, _, _, value = call(itemAPI("GetItemInfo"), link)
        level = okInfo and SafeNumber(value) or nil
    end
    if not level then
        bags.itemInfoPending = true
        return nil
    end
    levels[link] = level > 1 and level or false
    return levels[link] or nil
end

-- Sell price of the whole stack (0 when unknown).
function bags.SellPrice(info)
    local itemID = info and SafeNumber(info.itemID)
    if not itemID then return 0 end
    local ok, _, _, _, _, _, _, _, _, _, _, price = call(itemAPI("GetItemInfo"), itemID)
    return (ok and SafeNumber(price, 0) or 0) * SafeNumber(info.stackCount, 1)
end

function bags.BindType(info)
    local itemID = info and SafeNumber(info.itemID)
    if not itemID then return nil end
    local ok, _, _, _, _, _, _, _, _, _, _, _, _, _, bindType = call(itemAPI("GetItemInfo"), itemID)
    return ok and SafeNumber(bindType) or nil
end

-- Quest info for a slot: info, or nil plus true when the state is unknown.
function bags.QuestInfo(bag, slot)
    local get = container().GetContainerItemQuestInfo
    if type(get) ~= "function" then return nil, true end
    local ok, quest = pcall(get, bag, slot)
    if not ok or IsSecret(quest) then return nil, true end
    if quest == nil then return nil end
    if type(quest) ~= "table" or IsSecret(quest.isQuestItem) or IsSecret(quest.questID)
        or IsSecret(quest.isActive) then return nil, true end
    if not (quest.isQuestItem or quest.questID) then return nil end
    return quest
end

-- The equipment sets an item in a bag belongs to (BAG-13): the client's
-- comma-separated set names, "" when it is in a set the client did not name,
-- or nil.
function bags.EquipmentSets(bag, slot)
    local ok, inSet, setList = call(container().GetContainerItemEquipmentSetInfo, bag, slot)
    if not ok or IsSecret(inSet) or inSet ~= true then return nil end
    if IsSecret(setList) or type(setList) ~= "string" then return "" end
    return setList
end

-- Junk selling fails closed: an unknown quest state keeps the item.
function bags.MayBeQuestItem(bag, slot)
    local quest, unknown = bags.QuestInfo(bag, slot)
    return quest ~= nil or unknown == true, unknown == true
end

-- Junk: every poor item that is not protected, plus items marked as junk.
function bags:IsJunk(info)
    local itemID = info and SafeNumber(info.itemID)
    if not itemID then return false end
    local db = self.db
    if db and db.markedJunk[itemID] then return true end
    return SafeNumber(info.quality) == 0 and not (db and db.protectedJunk[itemID])
end

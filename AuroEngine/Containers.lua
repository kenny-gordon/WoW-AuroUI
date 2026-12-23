-- The player's bags: which containers they are, how many slots each has free
-- and what kind it is (general-purpose, reagent, herb...). Reads only.
-- AuroBags and AuroPanel both count with it, so they always agree.
local _, engine = ...
local SafeNumber, IsSecret = engine.SafeNumber, engine.IsSecret

local Containers = {}
engine.Containers = Containers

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
Containers.BAGS = {}
for bag = 0, equippedCount() do Containers.BAGS[#Containers.BAGS + 1] = bag end
local enum = rawget(_G, "Enum")
Containers.KEYRING = rawget(_G, "KEYRING_CONTAINER")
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

function Containers.InventorySlot(bag)
    if bag == 0 or (Containers.KEYRING ~= nil and bag == Containers.KEYRING) then return nil end
    local ok, id = call(container().ContainerIDToInventoryID or rawget(_G, "ContainerIDToInventoryID"), bag)
    return ok and SafeNumber(id) or nil
end

function Containers.SlotCount(bag)
    local ok, n = call(container().GetContainerNumSlots, bag)
    return ok and SafeNumber(n, 0) or 0
end

-- Free slots and the bag family, or 0 and 0.
function Containers.FreeIn(bag)
    local ok, free, family = call(container().GetContainerNumFreeSlots, bag)
    if not ok then return 0, 0 end
    return SafeNumber(free, 0), SafeNumber(family, 0)
end

-- The kind the equipped bag's own item says it is, or nil.
local function kindOfBagItem(bag)
    local inventory = Containers.InventorySlot(bag)
    if not inventory then return nil end
    local ok, itemID = call(rawget(_G, "GetInventoryItemID"), "player", inventory)
    itemID = ok and SafeNumber(itemID) or nil
    if itemID then
        local items = rawget(_G, "C_Item")
        local read, _, _, _, _, _, class, subclass = call(type(items) == "table" and items.GetItemInfoInstant, itemID)
        class, subclass = read and SafeNumber(class), read and SafeNumber(subclass)
        if class == QUIVER_CLASS then return AMMO end
        if class == CONTAINER_CLASS and SUBCLASS_KINDS[subclass] then return SUBCLASS_KINDS[subclass] end
    end
    local okBag, special = call(rawget(_G, "IsInventoryItemProfessionBag"), "player", inventory)
    return okBag and not IsSecret(special) and special == true and PROFESSION or nil
end

-- nil for a general-purpose bag, else its kind.
function Containers.Kind(bag)
    if Containers.KEYRING ~= nil and bag == Containers.KEYRING then return KEYRING_KIND end
    if bag == 0 then return nil end
    local _, family = Containers.FreeIn(bag)
    if family > 0 then
        for _, entry in ipairs(KINDS) do
            if band(family, entry.bits) ~= 0 then return entry end
        end
    end
    if bag == REAGENT_BAG then return REAGENT end
    local kind = kindOfBagItem(bag)
    return kind or (family > 0 and PROFESSION) or nil
end

-- General-purpose free and total slots, and free special slots.
function Containers.FreeSlots()
    local free, total, special = 0, 0, 0
    for _, bag in ipairs(Containers.BAGS) do
        local n = Containers.SlotCount(bag)
        if n > 0 then
            local open = Containers.FreeIn(bag)
            if Containers.Kind(bag) then
                special = special + open
            else
                free, total = free + open, total + n
            end
        end
    end
    return free, total, special
end

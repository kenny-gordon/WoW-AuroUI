-- Bag roles (BAG-18): what Blizzard's cleanup puts in each bag.
--
-- These are Blizzard's own per-bag settings ("Assign to" and "Ignore" on its
-- bag menu), kept by the game per character, so they hold with AuroBags off
-- too. AuroBags shows and changes them, and its Sort (Blizzard's cleanup)
-- follows them. The backpack and special bags take no role, as in
-- Blizzard's menu.
local _, bags = ...
local engine = AuroEngine
local IsSecret = engine.IsSecret

local function flag(name, fallback)
    local enum = rawget(_G, "Enum")
    local flags = type(enum) == "table" and enum.BagSlotFlags
    local value = type(flags) == "table" and flags[name]
    return type(value) == "number" and value or fallback
end

-- In the order of Blizzard's menu, which also names them (BAG_FILTER_LABELS).
bags.ROLES = {
    { flag = flag("ClassEquipment", 2), label = "Equipment" },
    { flag = flag("ClassConsumables", 4), label = "Consumables" },
    { flag = flag("ClassProfessionGoods", 8), label = "Profession goods" },
    { flag = flag("ClassJunk", 16), label = "Junk" },
    { flag = flag("ClassQuestItems", 32), label = "Quest items" },
    { flag = flag("ClassReagents", 128), label = "Reagents" },
}
local NO_SORT, NO_SELL = flag("DisableAutoSort", 1), flag("ExcludeJunkSell", 64)

local function isBag(bag) return bag >= 0 and bag <= bags.BAGS[#bags.BAGS] end

local function read(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, value = pcall(fn, ...)
    return ok and not IsSecret(value) and value == true
end

local function write(fn, ...)
    if type(fn) ~= "function" or not pcall(fn, ...) then
        bags.Say("the bag's setting could not be changed.")
        return
    end
    bags:Regroup()
end

local function getFlag(bag, value) return read(C_Container and C_Container.GetBagSlotFlag, bag, value) end
local function setFlag(bag, value, on) write(C_Container and C_Container.SetBagSlotFlag, bag, value, on) end

function bags.RoleLabel(role)
    local labels = rawget(_G, "BAG_FILTER_LABELS")
    local text = type(labels) == "table" and labels[role.flag]
    return type(text) == "string" and text or role.label
end

-- Whether the bag has a menu: an equipped bag or the backpack.
function bags.HasBagMenu(bag) return isBag(bag) and bags.SlotCount(bag) > 0 end

function bags.CanHaveRole(bag)
    return bag ~= 0 and bags.HasBagMenu(bag) and not bags.BagKind(bag)
        and type(C_Container and C_Container.SetBagSlotFlag) == "function"
end

function bags.HasRole(bag, role) return getFlag(bag, role.flag) end
function bags.SetRole(bag, role, on) setFlag(bag, role.flag, on) end

-- "Consumables, Junk", or nil for a bag without a role.
function bags.RoleText(bag)
    if not bags.CanHaveRole(bag) then return nil end
    local names = {}
    for _, role in ipairs(bags.ROLES) do
        if bags.HasRole(bag, role) then names[#names + 1] = bags.RoleLabel(role) end
    end
    return #names > 0 and table.concat(names, ", ") or nil
end

-- Left alone by the cleanup.
function bags.SkipsSort(bag)
    if bag == 0 then return read(C_Container and C_Container.GetBackpackAutosortDisabled) end
    return getFlag(bag, NO_SORT)
end
function bags.SetSkipsSort(bag, on)
    if bag == 0 then return write(C_Container and C_Container.SetBackpackAutosortDisabled, on) end
    setFlag(bag, NO_SORT, on)
end

-- Its junk is never sold, by Blizzard's button or AuroBags.
function bags.KeepsJunk(bag)
    if bag == 0 then return read(C_Container and C_Container.GetBackpackSellJunkDisabled) end
    return getFlag(bag, NO_SELL)
end
function bags.SetKeepsJunk(bag, on)
    if bag == 0 then return write(C_Container and C_Container.SetBackpackSellJunkDisabled, on) end
    setFlag(bag, NO_SELL, on)
end

-- Puts the item on the cursor into a bag, out of combat.
function bags:PutInBag(bag)
    if not isBag(bag) then return end
    if bags.InCombat() then return bags.Say("items can be moved after combat.") end
    if bag == 0 then
        local put = rawget(_G, "PutItemInBackpack")
        if type(put) == "function" then pcall(put) end
        return
    end
    local inventory, put = bags.InventorySlot(bag), rawget(_G, "PutItemInBag")
    if inventory and type(put) == "function" then pcall(put, inventory) end
end

-- AuroAlts data (ALT-01, ALT-05): character records in the module's
-- account-wide store, what is collected into them, and the read-only views
-- the window, tooltips and commands draw.
--
-- A read that fails or comes back partial never replaces what was recorded
-- and repair sets damaged records aside instead of deleting them.
local addonName, alts = ...
local engine = AuroEngine
_G.AuroAlts = alts
alts.name = addonName
local Data = {}
alts.Data = Data
local IsSecret, SafeNumber, SafeString, CanAccessTable = engine.IsSecret, engine.SafeNumber, engine.SafeString,
    engine.CanAccessTable

local function say(text) print("AuroAlts: " .. text) end
alts.Say = say

-- Recipes recorded before a profession name could be read wait here until
-- the profession is opened again and claims them.
Data.UNSORTED = "Other recipes"
-- Per-character tables every record carries.
local CHAR_TABLES = { "bags", "bank", "equipped", "mail", "currencies", "professions", "goldHistory", "lockouts",
    "cooldowns" }
-- Where items can be, in the window's column order.
Data.LOCATIONS = { "bags", "bank", "equipped", "mail" }
-- Gathering professions have no recipes; secondary ones every character can learn.
local GATHERING = { Herbalism = true, Mining = true, Skinning = true, Fishing = true }
local SECONDARY = { Cooking = true, Fishing = true, ["First Aid"] = true, Archaeology = true }
local DAY = 86400
Data.DAY = DAY
local HISTORY_DAYS = 90
Data.LOW_BAG_SLOTS = 4
-- Rest builds at 5% of a level per 8 hours resting (a quarter of that
-- elsewhere), up to one and a half levels.
local REST_RATE = 0.05 / (8 * 3600)
local REST_CAP = 1.5

local function now() return time() end

local function passed(ok, ...)
    if ok then return ... end
end

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return passed(pcall(fn, ...))
end
Data.Call = call

local function global(name) return rawget(_G, name) end
local function api(space, name)
    local t = global(space)
    return type(t) == "table" and t[name] or nil
end

-- Item lookups: Forever has these on C_Item only (no globals in its UI source).
local function itemInfo(item) return call(api("C_Item", "GetItemInfo"), item) end
Data.ItemInfo = itemInfo
local function itemInfoInstant(item)
    return call(api("C_Item", "GetItemInfoInstant"), item)
end
local function subClassName(class, subclass)
    return call(api("C_Item", "GetItemSubClassInfo"), class, subclass)
end

local function text(value) return SafeString(value) end

-- Names, colors and formatting -------------------------------------------------------------------

-- "Name-Realm" where the client has realms; GetUnitName leaves the player's
-- own realm off, and same-named characters on two realms must not share a record.
function alts.CurrentKey()
    local name = text(call(global("GetUnitName"), "player", true)) or text(call(global("UnitName"), "player"))
    if not name then return nil end
    local realm = text(call(global("GetRealmName")))
    if realm and not name:find("-", 1, true) then return name .. "-" .. realm end
    return name
end

function Data.ShortName(key) return key:match("^([^-]+)") or key end

function Data.ClassColor(class)
    local list = global("RAID_CLASS_COLORS")
    local color = type(class) == "string" and type(list) == "table" and list[class]
    if type(color) == "table" and type(color.r) == "number" then return color.r, color.g, color.b end
    return 0.7, 0.7, 0.7
end

function Data.ClassHex(class)
    local r, g, b = Data.ClassColor(class)
    local function byte(value) return math.floor(math.max(0, math.min(1, value)) * 255 + 0.5) end
    return string.format("|cff%02x%02x%02x", byte(r), byte(g), byte(b))
end

function Data.ColoredName(key, class, full)
    return Data.ClassHex(class) .. (full and key or Data.ShortName(key)) .. "|r"
end

function Data.TimeAgo(timestamp)
    if not timestamp then return "Never" end
    local diff = math.max(0, now() - timestamp)
    if diff < 60 then return "Just now" end
    if diff < 3600 then return math.floor(diff / 60) .. "m ago" end
    if diff < DAY then return math.floor(diff / 3600) .. "h ago" end
    return math.floor(diff / DAY) .. "d ago"
end

local function grouped(n)
    local s = tostring(math.floor(n))
    local sign, digits = s:match("^(-?)(%d+)$")
    if not digits then return s end
    digits = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return sign .. digits
end
Data.Grouped = grouped

-- Full coin text with the client's coin icons.
function Data.Money(copper)
    copper = math.max(0, tonumber(copper) or 0)
    local result = call(api("C_CurrencyInfo", "GetCoinTextureString") or global("GetCoinTextureString"), copper)
    if type(result) == "string" and not IsSecret(result) then return result end
    return grouped(copper / 10000) .. "g"
end

-- Compact gold for narrow cells: whole gold above 10g, gold and silver below.
function Data.MoneyShort(copper)
    copper = math.max(0, tonumber(copper) or 0)
    local gold = math.floor(copper / 10000)
    local Skin = engine.Skin
    if gold >= 10 then return grouped(gold) .. Skin:Hex("caution") .. "g|r" end
    return gold .. Skin:Hex("caution") .. "g|r " .. math.floor((copper % 10000) / 100) .. Skin:Hex("silver") .. "s|r"
end

-- A signed gold change, green for gains and red for losses.
function Data.MoneyDelta(copper)
    local Skin = engine.Skin
    if not copper then return Skin:Hex("dim") .. "-|r" end
    local gold = math.floor(math.abs(copper) / 10000)
    if gold == 0 then return Skin:Hex("dim") .. "0g|r" end
    if copper > 0 then return Skin:Hex("good") .. "+" .. grouped(gold) .. "g|r" end
    return Skin:Hex("bad") .. "-" .. grouped(gold) .. "g|r"
end

-- Storage and repair -----------------------------------------------------------------------------
-- store.global: chars (by key), items (itemID -> { name, quality }, shared),
-- craftableBy (itemID -> key -> profession), recipeInfo (itemID -> what it
-- teaches), hidden (key -> true), view (window state), minimap (LibDBIcon),
-- damaged (what repair set aside).

local store

local function tableIn(parent, key)
    if type(parent[key]) ~= "table" then parent[key] = {} end
    return parent[key]
end
Data.Table = tableIn

-- A saved item count.
function Data.Count(value)
    return type(value) == "number" and value > 0 and value or 0
end
local count = Data.Count

-- Brings the store to its shape, field by field. Bad item counts and cache
-- entries are dropped; a character record, or the record list, that is not
-- a table is set aside under damaged, never deleted. Returns what it fixed.
function Data.Repair(data)
    store = data
    local fixed = {}
    local function note(what) fixed[#fixed + 1] = what end
    local damaged
    local function setAside(key, value)
        if damaged == nil and data.damaged ~= nil and type(data.damaged) ~= "table" then
            -- Even a damaged "damaged" is kept.
            data.damaged = { { key = "damaged", value = data.damaged, at = now() } }
        end
        damaged = tableIn(data, "damaged")
        damaged[#damaged + 1] = { key = tostring(key), value = value, at = now() }
    end
    if data.damaged ~= nil and type(data.damaged) ~= "table" then
        setAside("damaged", nil)
        table.remove(data.damaged)
        note("damaged")
    end
    if type(data.chars) ~= "table" then
        if data.chars ~= nil then
            setAside("chars", data.chars)
            note("chars")
        end
        data.chars = {}
    end
    for _, key in ipairs({ "craftableBy", "recipeInfo", "hidden", "items", "view", "minimap" }) do
        if data[key] ~= nil and type(data[key]) ~= "table" then note(key) end
        tableIn(data, key)
    end
    -- LibDBIcon's { hide, minimapPos }; the button starts at 220 degrees.
    local minimap = data.minimap
    if type(minimap.minimapPos) ~= "number" then
        if minimap.minimapPos ~= nil then note("minimap.minimapPos") end
        minimap.minimapPos = 220
    end
    if minimap.hide ~= nil and type(minimap.hide) ~= "boolean" then
        minimap.hide = nil
        note("minimap.hide")
    end
    local used = {}
    for key, char in pairs(data.chars) do
        if type(key) ~= "string" or type(char) ~= "table" then
            setAside(key, char)
            data.chars[key] = nil
            note("chars." .. tostring(key))
        else
            for _, field in ipairs(CHAR_TABLES) do
                if char[field] ~= nil and type(char[field]) ~= "table" then note(key .. "." .. field) end
                tableIn(char, field)
            end
            for _, where in ipairs(Data.LOCATIONS) do
                for itemID, value in pairs(char[where]) do
                    if type(itemID) ~= "number" or count(value) <= 0 then
                        char[where][itemID] = nil
                    else
                        used[itemID] = true
                    end
                end
            end
            for name, cooldown in pairs(char.cooldowns) do
                if type(name) ~= "string" or type(cooldown) ~= "table" or type(cooldown.readyAt) ~= "number"
                    or type(cooldown.profession) ~= "string" then
                    char.cooldowns[name] = nil
                end
            end
            for name, prof in pairs(char.professions) do
                if type(name) ~= "string" or type(prof) ~= "table" then
                    setAside(key .. ".professions." .. tostring(name), prof)
                    char.professions[name] = nil
                    note(key .. ".professions")
                else
                    tableIn(prof, "recipes")
                end
            end
        end
    end
    for itemID, entry in pairs(data.items) do
        if not used[itemID] or type(entry) ~= "table" or type(entry[1]) ~= "string" then data.items[itemID] = nil end
    end
    for itemID, crafters in pairs(data.craftableBy) do
        if type(crafters) ~= "table" then
            data.craftableBy[itemID] = nil
        else
            for key, prof in pairs(crafters) do
                if not data.chars[key] or type(prof) ~= "string" then crafters[key] = nil end
            end
            if not next(crafters) then data.craftableBy[itemID] = nil end
        end
    end
    for key in pairs(data.hidden) do
        if not data.chars[key] then data.hidden[key] = nil end
    end
    if #fixed > 0 then
        engine.Log:Warn(addonName, "data.repair", "Repaired saved character data: " .. table.concat(fixed, ", ")
            .. (damaged and ". Damaged records were kept aside." or "."))
    end
    return fixed
end

-- Name, icon and quality for an item from the shared cache and the client.
function Data.ItemMeta(itemID)
    local name, quality, icon
    local cached = store and store.items[itemID]
    if cached then name, quality = cached[1], cached[2] end
    if not name then
        local live, _, liveQuality = itemInfo(itemID)
        if text(live) then name, quality = live, quality or liveQuality end
    end
    local _, _, _, _, texture = itemInfoInstant(itemID)
    icon = SafeNumber(texture) or (not IsSecret(texture) and type(texture) == "string" and texture or nil)
    return name or ("Item " .. itemID), icon or 134400, SafeNumber(quality, 1)
end

function Data.DeleteCharacter(data, key)
    if not data.chars[key] then return false end
    data.chars[key] = nil
    data.hidden[key] = nil
    for itemID, crafters in pairs(data.craftableBy) do
        crafters[key] = nil
        if not next(crafters) then data.craftableBy[itemID] = nil end
    end
    return true
end

-- Whether a character takes part in account views; tooltips can be limited
-- to the current faction, since mail does not cross factions.
function Data.Include(data, key, char, tooltip)
    if data.hidden[key] then return false end
    if tooltip and alts.db and alts.db.tooltipFaction == "same" then
        local mine = text(call(global("UnitFactionGroup"), "player"))
        if char.faction and mine and char.faction ~= mine then return false end
    end
    return true
end

function Data.IsHidden(data, key) return data.hidden[key] == true end

function Data.SetHidden(data, key, hidden) data.hidden[key] = hidden and true or nil end

-- Collection -------------------------------------------------------------------------------------

local pendingItems, scanWarnings = {}, {}

-- Notes an item's name in the shared cache, asking the client to load it if needed.
local function remember(itemID, quality, fallbackName)
    if not store then return end
    local name, _, liveQuality = itemInfo(itemID)
    if not text(name) then name = call(api("C_Item", "GetItemNameByID"), itemID) end
    name = text(name)
    quality = SafeNumber(liveQuality) or SafeNumber(quality)
    local known = store.items[itemID]
    if name then
        store.items[itemID] = { name, quality or (known and known[2]) }
    elseif not known then
        if type(fallbackName) == "string" then store.items[itemID] = { fallbackName, quality } end
        pendingItems[itemID] = true
        call(api("C_Item", "RequestLoadItemDataByID"), itemID)
    end
end

Data.Remember = remember

-- Fills in names that were still loading when an item was first recorded.
function Data.BackfillItem(data, itemID)
    if not pendingItems[itemID] then return false end
    local name, _, quality = itemInfo(itemID)
    if not text(name) then return false end
    pendingItems[itemID] = nil
    data.items[itemID] = { name, SafeNumber(quality) }
    return true
end

local function whole(value, minimum)
    value = SafeNumber(value)
    if not value or value < minimum or value == math.huge or value % 1 ~= 0 then return nil end
    return value
end

local function itemFromLink(link)
    if IsSecret(link) or type(link) ~= "string" then return nil end
    return tonumber(link:match("item:(%d+)"))
end

local function addItem(items, itemID, amount, quality)
    if not items[itemID] then remember(itemID, quality) end
    items[itemID] = count(items[itemID]) + amount
end

-- Reads one container into items; false (recording nothing) when any part
-- of it cannot be read, so a partial scan never replaces a good snapshot.
local function scanContainer(bag, items, slots)
    local numSlots = api("C_Container", "GetContainerNumSlots")
    local slotInfo = api("C_Container", "GetContainerItemInfo")
    if type(numSlots) ~= "function" or type(slotInfo) ~= "function" then return false end
    local ok, size = pcall(numSlots, bag)
    size = ok and whole(size, 0)
    if not size then return false end
    for slot = 1, size do
        local read, info = pcall(slotInfo, bag, slot)
        if not read or IsSecret(info) then return false end
        if info ~= nil then
            if not CanAccessTable(info) then return false end
            local stack = info.stackCount
            if IsSecret(stack) then return false end
            local itemID = whole(info.itemID, 1)
            local amount = stack == nil and 1 or whole(stack, 1)
            if not itemID or not amount then return false end
            addItem(items, itemID, amount, info.quality)
            slots.used = slots.used + 1
        end
    end
    slots.total = slots.total + size
    return true
end

local function scanResult(kind, ok)
    if ok then
        scanWarnings[kind] = nil
        return true
    end
    if not scanWarnings[kind] then
        scanWarnings[kind] = true
        say("could not read your " .. kind .. "; the last record was kept.")
    end
    return false
end

-- The backpack, the bags and, where there is one, the reagent bag.
function Data.CollectBags(char)
    local items, slots = {}, { used = 0, total = 0 }
    local last = (tonumber(global("NUM_BAG_SLOTS")) or 4) + (tonumber(global("NUM_REAGENTBAG_SLOTS")) or 0)
    for bag = 0, last do
        if not scanContainer(bag, items, slots) then return scanResult("bags", false) end
    end
    scanResult("bags", true)
    char.bags, char.bagSlots = items, slots
    return true
end

-- The bank and its bags, or the tabs of the newer tabbed bank.
-- Forever's character bank has nine tabs (containers 6 to 14); the account's follow them.
local CHARACTER_BANK_TABS = 9
local function bankContainers()
    local list = {}
    local enum = global("Enum")
    local tab = type(enum) == "table" and type(enum.BagIndex) == "table" and enum.BagIndex.CharacterBankTab_1
    if type(tab) == "number" then
        for i = 0, CHARACTER_BANK_TABS - 1 do list[#list + 1] = tab + i end
        return list
    end
    list[1] = tonumber(global("BANK_CONTAINER")) or -1
    local first = (tonumber(global("NUM_BAG_SLOTS")) or 4) + (tonumber(global("NUM_REAGENTBAG_SLOTS")) or 0) + 1
    for bag = first, first + (tonumber(global("NUM_BANKBAGSLOTS")) or 7) - 1 do list[#list + 1] = bag end
    return list
end

function Data.CollectBank(char)
    local items, slots = {}, { used = 0, total = 0 }
    local ok = true
    for _, bag in ipairs(bankContainers()) do ok = ok and scanContainer(bag, items, slots) end
    -- An open bank always has slots; none means the client did not answer.
    if not scanResult("bank", ok and slots.total > 0) then return false end
    char.bank, char.bankSeen = items, now()
    return true
end

-- Worn gear, slots 1 to 19.
function Data.CollectEquipped(char)
    local getID = global("GetInventoryItemID")
    if type(getID) ~= "function" then return false end
    local items = {}
    for slot = 1, 19 do
        local ok, raw = pcall(getID, "player", slot)
        -- An unreadable slot keeps the last record; an empty one reads nil.
        if not ok or IsSecret(raw) then return false end
        local itemID = whole(raw, 1)
        if raw ~= nil and not itemID then return false end
        if itemID then addItem(items, itemID, 1, call(global("GetInventoryItemQuality"), "player", slot)) end
    end
    char.equipped = items
    return true
end

-- The open mailbox: attachments, gold and the soonest expiry worth knowing.
function Data.CollectMail(char)
    local numItems = global("GetInboxNumItems")
    if type(numItems) ~= "function" then return false end
    local total = whole(call(numItems), 0)
    if not total then return false end
    local items, money, soonest = {}, 0, nil
    local attachments = tonumber(global("ATTACHMENTS_MAX_RECEIVE")) or 16
    -- A message or attachment that cannot be read keeps the last record.
    for i = 1, total do
        local ok, _, _, _, _, cash, _, daysLeft, hasItem = pcall(global("GetInboxHeaderInfo"), i)
        if not ok or IsSecret(cash) or IsSecret(hasItem) then return false end
        cash, daysLeft = SafeNumber(cash, 0), SafeNumber(daysLeft)
        local withItem = rawequal(hasItem, true) or type(hasItem) == "number"
        money = money + cash
        if withItem then
            for j = 1, attachments do
                local read, name, itemID, _, stack, quality = pcall(global("GetInboxItem"), i, j)
                if not read or IsSecret(name) or IsSecret(itemID) or IsSecret(stack) then return false end
                itemID = whole(itemID, 1) or (text(name) and itemFromLink(call(global("GetInboxItemLink"), i, j)))
                if itemID then
                    addItem(items, itemID, whole(stack, 1) or 1, quality)
                elseif name ~= nil then
                    return false
                end
            end
        end
        if daysLeft and (cash > 0 or withItem) then soonest = math.min(soonest or daysLeft, daysLeft) end
    end
    char.mail, char.mailMoney, char.mailSeen = items, money, now()
    char.mailExpires = soonest and (now() + soonest * DAY) or nil
    return true
end

-- Mail this account sent to one of its own characters waits in that mailbox.
function Data.AddMail(data, key, items, money)
    local char = data.chars[key]
    if not char then return false end
    local mail = tableIn(char, "mail")
    for _, item in ipairs(items or {}) do
        if not mail[item.itemID] then remember(item.itemID, item.quality, item.name) end
        mail[item.itemID] = count(mail[item.itemID]) + (item.count or 1)
    end
    char.mailMoney = (tonumber(char.mailMoney) or 0) + (money or 0)
    local expires = now() + 30 * DAY
    char.mailExpires = math.min(tonumber(char.mailExpires) or expires, expires)
    return true
end

-- Only what is read replaces saved currencies (a8b121b): an empty list
-- changes nothing; unreadable entries and those under collapsed headers keep
-- their last amount; a currency read at zero is removed.
function Data.CollectCurrencies(char)
    local size = SafeNumber(call(api("C_CurrencyInfo", "GetCurrencyListSize")), 0)
    if size <= 0 then return false end
    local currencies, seen, partial = {}, {}, false
    for i = 1, size do
        local info = call(api("C_CurrencyInfo", "GetCurrencyListInfo"), i)
        if not CanAccessTable(info) then
            partial = true
        elseif rawequal(info.isHeader, true) then
            partial = partial or rawequal(info.isHeaderExpanded, false)
        else
            local quantity, name = SafeNumber(info.quantity), text(info.name)
            local id = SafeNumber(info.currencyTypesID) or SafeNumber(info.currencyID) or name
            if id and quantity and (quantity <= 0 or name) then
                seen[id] = true
                if quantity > 0 then
                    currencies[id] = { name = name, quantity = quantity, icon = SafeNumber(info.iconFileID, 134400) }
                end
            else
                partial = true
            end
        end
    end
    if partial then
        for id, saved in pairs(char.currencies) do
            if not seen[id] then currencies[id] = saved end
        end
    end
    char.currencies = currencies
    return true
end

-- Skill levels from the spellbook's profession list; recipes come from scans.
function Data.CollectProfessions(char)
    local getList, getInfo = global("GetProfessions"), global("GetProfessionInfo")
    if type(getList) ~= "function" or type(getInfo) ~= "function" then return false end
    local profs, seen, unreadable = char.professions, {}, false
    for _, index in pairs({ call(getList) }) do
        local name, icon, skill, max = call(getInfo, index)
        name = text(name)
        unreadable = unreadable or name == nil
        if name then
            local prof = tableIn(profs, name)
            tableIn(prof, "recipes")
            prof.skill = SafeNumber(skill, prof.skill or 0)
            prof.max = SafeNumber(max, prof.max or 0)
            prof.icon = SafeNumber(icon, prof.icon or 134400)
            prof.listed = true
            seen[name] = true
        end
    end
    -- Only a profession this list reported before and no longer does was
    -- unlearned, and only a non-empty list can say so.
    if next(seen) and not unreadable then
        for name, prof in pairs(profs) do
            if not seen[name] and prof.listed then profs[name] = nil end
        end
    end
    return true
end

-- One gold reading per day for the last 90 days (ALT-05).
function Data.RecordGold(char)
    if type(char.gold) ~= "number" then return end
    local today = math.floor(now() / DAY)
    local history = tableIn(char, "goldHistory")
    history[today] = char.gold
    for day in pairs(history) do
        if type(day) ~= "number" or day < today - HISTORY_DAYS then history[day] = nil end
    end
end

-- Gold change over the last days, or nil before there is an older reading.
function Data.GoldDelta(char, days)
    local history = char.goldHistory
    if type(history) ~= "table" then return nil end
    local today = math.floor(now() / DAY)
    local best, earliest
    for day in pairs(history) do
        if type(day) == "number" then
            if day <= today - days and (not best or day > best) then best = day end
            if day < today and (not earliest or day < earliest) then earliest = day end
        end
    end
    local base = best or earliest
    if not base then return nil end
    return (tonumber(char.gold) or 0) - (tonumber(history[base]) or 0)
end

-- Experience and rest, for the rested column; nothing at the level cap.
function Data.CollectXP(char)
    local cap = SafeNumber(call(global("GetMaxPlayerLevel"))) or tonumber(global("MAX_PLAYER_LEVEL"))
    char.maxLevel = cap and (tonumber(char.level) or 0) >= cap or nil
    -- A value that cannot be read keeps the last one; no rest reads nil.
    local xp, xpMax = SafeNumber(call(global("UnitXP"), "player")), SafeNumber(call(global("UnitXPMax"), "player"))
    if xp == nil or xpMax == nil then return false end
    local ok, rested = pcall(global("GetXPExhaustion"))
    if not ok or IsSecret(rested) then return false end
    char.xp, char.xpMax, char.rested = xp, xpMax, SafeNumber(rested, 0)
    char.resting = rawequal(call(global("IsResting")), true)
    char.restSeen = now()
    return true
end

-- Rested experience as a share of the level (0 to 150) and seconds until
-- full; offline characters are estimated from when they were last seen.
function Data.Rested(char, live)
    local max = tonumber(char.xpMax) or 0
    if char.maxLevel or max <= 0 then return nil end
    local cap = max * REST_CAP
    local rate = max * REST_RATE * (char.resting and 1 or 0.25)
    local rested = tonumber(char.rested) or 0
    if not live and tonumber(char.restSeen) then rested = rested + math.max(0, now() - char.restSeen) * rate end
    rested = math.min(cap, rested)
    return rested / max * 100, rested < cap and (cap - rested) / rate or 0
end

-- Saved raids and dungeons with their reset times.
function Data.CollectLockouts(char)
    local numSaved = global("GetNumSavedInstances")
    if type(numSaved) ~= "function" then return false end
    local total = whole(call(numSaved), 0)
    if not total then return false end
    local list = {}
    for i = 1, total do
        local ok, name, _, reset, _, locked, extended, _, isRaid, size, difficulty, encounters, progress =
            pcall(global("GetSavedInstanceInfo"), i)
        if not ok or not text(name) or IsSecret(reset) then return false end
        reset = SafeNumber(reset, 0)
        local saved = rawequal(locked, true) or rawequal(extended, true)
        if text(name) and saved and reset > 0 then
            list[#list + 1] = {
                name = text(name), resetAt = now() + reset, raid = rawequal(isRaid, true),
                size = SafeNumber(size), difficulty = text(difficulty),
                encounters = SafeNumber(encounters, 0), progress = SafeNumber(progress, 0),
            }
        end
    end
    char.lockouts = list
    return true
end

-- Where the character is and where its hearthstone goes.
function Data.CollectLocation(char)
    char.zone = text(call(global("GetRealZoneText"))) or text(call(global("GetZoneText"))) or char.zone
    char.subzone = text(call(global("GetSubZoneText")))
    char.bind = text(call(global("GetBindLocation"))) or char.bind
end

-- The current gold, or nil where the client cannot say.
function Data.Gold() return SafeNumber(call(global("GetMoney"))) end

function Data.CollectCharacter(data, key)
    local char = tableIn(data.chars, key)
    for _, field in ipairs(CHAR_TABLES) do tableIn(char, field) end
    local _, class = call(global("UnitClass"), "player")
    char.class = text(class) or char.class
    char.level = SafeNumber(call(global("UnitLevel"), "player")) or char.level
    char.faction = text(call(global("UnitFactionGroup"), "player")) or char.faction
    char.gold = Data.Gold() or char.gold
    Data.CollectCurrencies(char)
    Data.CollectBags(char)
    Data.CollectEquipped(char)
    Data.CollectProfessions(char)
    Data.RecordGold(char)
    Data.CollectXP(char)
    Data.CollectLocation(char)
    char.lastSeen = now()
    return char
end

-- Professions and recipes ------------------------------------------------------------------------

-- The open profession's name and skill. Some clients give an empty child
-- profession name: the base profession, the older skill line and the known
-- professions' skill lines are tried in turn.
local function openProfession()
    local ui = global("C_TradeSkillUI")
    local info = type(ui) == "table" and call(ui.GetChildProfessionInfo)
    if CanAccessTable(info) and text(info.professionName) then
        return text(info.professionName), info.skillLevel, info.maxSkillLevel
    end
    local base = type(ui) == "table" and call(ui.GetBaseProfessionInfo)
    if CanAccessTable(base) and text(base.professionName) then
        return text(base.professionName),
            SafeNumber(base.skillLevel) or (CanAccessTable(info) and SafeNumber(info.skillLevel) or nil),
            base.maxSkillLevel
    end
    local name, skill, max = call(type(ui) == "table" and ui.GetTradeSkillLine)
    if not text(name) then name, skill, max = call(global("GetTradeSkillLine")) end
    if text(name) and name ~= "UNKNOWN" then return name, skill, max end
    local id = CanAccessTable(info) and (SafeNumber(info.parentProfessionID) or SafeNumber(info.professionID))
    if id then
        for _, index in pairs({ call(global("GetProfessions")) }) do
            local profName, _, profSkill, profMax, _, _, line = call(global("GetProfessionInfo"), index)
            if SafeNumber(line) == id and text(profName) then return profName, profSkill, profMax end
        end
    end
end

local function professionRecord(char, name, skill, max)
    local prof = tableIn(char.professions, name)
    prof.recipes = {}
    prof.icon = prof.icon or 134400
    skill, max = SafeNumber(skill), SafeNumber(max)
    if skill and skill > 0 then prof.skill = skill else prof.skill = prof.skill or 0 end
    if max and max > 0 then prof.max = max else prof.max = prof.max or 0 end
    prof.scanned = now()
    return prof
end

local function clearCrafters(data, key, profName)
    for itemID, crafters in pairs(data.craftableBy) do
        if crafters[key] == profName then
            crafters[key] = nil
            if not next(crafters) then data.craftableBy[itemID] = nil end
        end
    end
end

-- A window showing someone else's recipes: linked, guild, NPC or rune forging.
local function foreignProfession()
    local ui = global("C_TradeSkillUI")
    for _, name in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting", "IsRuneforging" }) do
        local value = type(ui) == "table" and call(ui[name])
        if value == nil or value == false then value = call(global(name)) end
        if rawequal(value, true) then return true end
    end
    return false
end

local function reagent(list, name, amount, link, itemID)
    amount = whole(amount, 1)
    itemID = whole(itemID, 1) or itemFromLink(link)
    if amount and (itemID or text(name)) then list[#list + 1] = { itemID = itemID, count = amount, name = text(name) } end
end

-- Basic reagents through the schematic, or the older per-reagent calls.
local function modernReagents(recipeID)
    local ui, list = global("C_TradeSkillUI"), {}
    local schematic = call(ui.GetRecipeSchematic, recipeID, false)
    if CanAccessTable(schematic) and CanAccessTable(schematic.reagentSlotSchematics) then
        -- A slot that cannot be read leaves the reagents unknown, never short.
        for _, slot in ipairs(schematic.reagentSlotSchematics) do
            if not CanAccessTable(slot) or IsSecret(slot.reagentType) then return nil end
            -- Basic reagents only (type 1); optional and finishing ones are choices.
            if slot.reagentType == nil or slot.reagentType == 1 then
                local first = CanAccessTable(slot.reagents) and slot.reagents[1] or nil
                if not CanAccessTable(first) then return nil end
                local before = #list
                reagent(list, nil, slot.quantityRequired, nil, first.itemID)
                if #list == before then return nil end
            end
        end
        return list
    end
    for i = 1, SafeNumber(call(ui.GetRecipeNumReagents, recipeID), 0) do
        local name, _, amount = call(ui.GetRecipeReagentInfo, recipeID, i)
        reagent(list, name, amount, call(ui.GetRecipeReagentItemLink, recipeID, i))
    end
    return list
end

local function legacyReagents(numFunc, infoFunc, linkFunc, index)
    local list = {}
    for i = 1, SafeNumber(call(numFunc, index), 0) do
        local name, _, amount = call(infoFunc, index, i)
        reagent(list, name, amount, call(linkFunc, index, i))
    end
    return list
end

-- Cooldowns seen by the running scan: recipe name -> seconds left (Cooldowns.lua).
local cooldownScan
local function noteCooldown(name, seconds)
    if not cooldownScan or not text(name) then return end
    cooldownScan[name] = SafeNumber(seconds, 0)
end

local function scanModern(prof)
    local ui = global("C_TradeSkillUI")
    local ids = call(ui.GetAllRecipeIDs)
    if not CanAccessTable(ids) then return false end
    for _, recipeID in ipairs(ids) do
        local info = call(ui.GetRecipeInfo, recipeID)
        if not CanAccessTable(info) or IsSecret(info.learned) then return false end
        if rawequal(info.learned, true) then
            local out = call(ui.GetRecipeOutputItemData, recipeID)
            if type(ui.GetRecipeCooldown) == "function" then
                noteCooldown(text(info.name), call(ui.GetRecipeCooldown, recipeID))
            end
            prof.recipes[recipeID] = {
                recipeID = recipeID, name = text(info.name) or ("Recipe " .. recipeID),
                icon = SafeNumber(info.icon, 134400),
                itemID = CanAccessTable(out) and SafeNumber(out.itemID) or nil,
                reagents = modernReagents(recipeID),
            }
        end
    end
    return true
end

local function scanTradeSkills(prof)
    for i = 1, SafeNumber(call(global("GetNumTradeSkills")), 0) do
        local name, kind = call(global("GetTradeSkillInfo"), i)
        kind = text(kind)
        if text(name) and kind ~= "header" and kind ~= "subheader" then
            if type(global("GetTradeSkillCooldown")) == "function" then
                noteCooldown(name, call(global("GetTradeSkillCooldown"), i))
            end
            local link = call(global("GetTradeSkillRecipeLink"), i)
            -- Row numbers change with filters, so recipes without a spell ID key by name.
            local id = (type(link) == "string" and not IsSecret(link) and tonumber(link:match("enchant:(%d+)"))) or name
            prof.recipes[id] = {
                recipeID = id, name = name, icon = SafeNumber(call(global("GetTradeSkillIcon"), i), 134400),
                itemID = itemFromLink(call(global("GetTradeSkillItemLink"), i)),
                reagents = legacyReagents(global("GetTradeSkillNumReagents"), global("GetTradeSkillReagentInfo"),
                    global("GetTradeSkillReagentItemLink"), i),
            }
        end
    end
end

local function scanCrafts(prof)
    for i = 1, SafeNumber(call(global("GetNumCrafts")), 0) do
        local name, _, kind = call(global("GetCraftInfo"), i)
        kind = text(kind)
        if text(name) and kind ~= "header" and kind ~= "subheader" then
            prof.recipes[name] = {
                recipeID = name, name = name, icon = SafeNumber(call(global("GetCraftIcon"), i), 134400),
                itemID = itemFromLink(call(global("GetCraftItemLink"), i)),
                reagents = legacyReagents(global("GetCraftNumReagents"), global("GetCraftReagentInfo"),
                    global("GetCraftReagentItemLink"), i),
            }
        end
    end
end

-- Recipes the open profession now owns leave the unsorted bucket.
local function claimUnsorted(data, key, char, prof)
    local bucket = char.professions[Data.UNSORTED]
    if not bucket then return end
    for id in pairs(prof.recipes) do bucket.recipes[id] = nil end
    if next(bucket.recipes) then return end
    char.professions[Data.UNSORTED] = nil
    clearCrafters(data, key, Data.UNSORTED)
end

-- Records the open profession window's recipes. True when it recorded.
function Data.ScanOpenProfession(data, key)
    local char = data.chars[key]
    if not char then return false end
    tableIn(char, "professions")
    local profName, skill, max, scan
    local ui = global("C_TradeSkillUI")
    if type(ui) == "table" and type(ui.GetAllRecipeIDs) == "function" then
        profName, skill, max = openProfession()
        scan = scanModern
    end
    if not text(profName) and type(global("GetTradeSkillLine")) == "function"
        and type(global("GetNumTradeSkills")) == "function" then
        profName, skill, max = call(global("GetTradeSkillLine"))
        scan = scanTradeSkills
    end
    if (not text(profName) or profName == "UNKNOWN") and type(global("GetCraftDisplaySkillLine")) == "function"
        and type(global("GetNumCrafts")) == "function" then
        profName, skill, max = call(global("GetCraftDisplaySkillLine"))
        scan = scanCrafts
    end
    profName = text(profName)
    if not profName or profName == "UNKNOWN" or foreignProfession() then return false end
    local existing = char.professions[profName]
    local previous = type(existing) == "table" and type(existing.recipes) == "table" and existing.recipes or {}
    local prof = professionRecord(char, profName, skill, max)
    cooldownScan = {}
    local scanned = scan(prof)
    local cooldowns = cooldownScan
    cooldownScan = nil
    -- A failed scan, or an empty list while the window loads, keeps what was recorded.
    if scanned == false or (not next(prof.recipes) and next(previous)) then
        prof.recipes = previous
        return false
    end
    if scan ~= scanModern then
        -- The older lists show only what filters and open headers allow, so
        -- recipes missing from them are kept: recipes are not unlearned
        -- without dropping the profession, which removes the whole record.
        local names = {}
        for _, recipe in pairs(prof.recipes) do names[recipe.name] = true end
        for id, recipe in pairs(previous) do
            if prof.recipes[id] == nil and not names[recipe.name] then prof.recipes[id] = recipe end
        end
    end
    clearCrafters(data, key, profName)
    for _, recipe in pairs(prof.recipes) do
        if recipe.itemID then tableIn(data.craftableBy, recipe.itemID)[key] = profName end
    end
    if Data.RecordCooldowns then Data.RecordCooldowns(char, profName, cooldowns) end
    claimUnsorted(data, key, char, prof)
    return true
end

-- Whether a character has recorded a recipe with this name.
function Data.Knows(char, name)
    if type(name) ~= "string" then return false end
    name = name:lower()
    for _, prof in pairs(char.professions) do
        for _, recipe in pairs(prof.recipes) do
            if type(recipe) == "table" and type(recipe.name) == "string" and recipe.name:lower() == name then
                return true
            end
        end
    end
    return false
end

-- Recipe items: who can learn them --------------------------------------------------------------

local RECIPE_CLASS = 9
local RECIPE_PROFESSIONS = {
    [1] = "Leatherworking", [2] = "Tailoring", [3] = "Engineering", [4] = "Blacksmithing", [5] = "Cooking",
    [6] = "Alchemy", [7] = "First Aid", [8] = "Enchanting", [9] = "Fishing", [10] = "Jewelcrafting",
    [11] = "Inscription",
}

local function itemClass(itemID)
    local _, _, _, _, _, class, subclass = itemInfoInstant(itemID)
    class, subclass = SafeNumber(class), SafeNumber(subclass)
    if class then return class, subclass end
    local info = { itemInfo(itemID) }
    return SafeNumber(info[12]), SafeNumber(info[13])
end

function Data.IsRecipeItem(itemID)
    local class, subclass = itemClass(itemID)
    return class == RECIPE_CLASS and subclass ~= nil and subclass > 0
end

-- "Requires %s (%d)" as a pattern capturing the profession and level.
local skillPattern
local function pattern()
    if not skillPattern then
        local format = global("ITEM_MIN_SKILL")
        format = type(format) == "string" and format or "Requires %s (%d)"
        format = format:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
        format = format:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
        skillPattern = "^" .. format:gsub("\1", "(.+)"):gsub("\2", "(%%d+)") .. "$"
    end
    return skillPattern
end

-- An item's tooltip lines without showing one.
local function tooltipLines(itemID)
    local data = call(api("C_TooltipInfo", "GetItemByID"), itemID)
    if CanAccessTable(data) and CanAccessTable(data.lines) then return data.lines end
end

-- A recipe's profession and required skill, and whether the current
-- character already knows it. lines: { leftText = ... } tables or strings.
local function parseLines(lines)
    local profession, skill, known
    local knownText = global("ITEM_SPELL_KNOWN")
    knownText = type(knownText) == "string" and knownText or "Already known"
    for _, line in ipairs(CanAccessTable(lines) and lines or {}) do
        local value
        if CanAccessTable(line) then value = text(line.leftText) else value = text(line) end
        if value then
            local p, s = value:match(pattern())
            if p and not profession then profession, skill = p, tonumber(s) end
            if value == knownText then known = true end
        end
    end
    return profession, skill, known
end
Data.ParseLines = parseLines

-- What a recipe item teaches: its profession, the skill it needs and the
-- recipe's name. Cached once its tooltip could be read; nil for other items.
function Data.RecipeInfo(data, itemID, lines)
    if type(itemID) ~= "number" then return nil end
    local cached = data.recipeInfo[itemID]
    local _, _, known = parseLines(lines)
    if type(cached) == "table" then return cached, known end
    local class, subclass = itemClass(itemID)
    if class ~= RECIPE_CLASS or not subclass or subclass == 0 then return nil end
    local name = text(itemInfo(itemID)) or text(call(api("C_Item", "GetItemNameByID"), itemID))
    local read = lines
    if not CanAccessTable(read) or #read == 0 then read = tooltipLines(itemID) end
    local profession, skill
    profession, skill, known = parseLines(read)
    local info = {
        profession = profession or text(subClassName(RECIPE_CLASS, subclass)) or RECIPE_PROFESSIONS[subclass],
        skill = skill or 0,
        teaches = name and (name:match("^[^:]+:%s*(.+)$") or name),
    }
    if not info.profession then return nil end
    if name and read and #read > 1 then data.recipeInfo[itemID] = info end
    return info, known
end

local STATUS_ORDER = { learn = 1, skill = 2, known = 3 }

-- Every character with the recipe's profession and its status: "learn"
-- (can learn now), "skill" (needs more skill) or "known".
function Data.Learners(data, info, current, currentKnows, tooltip)
    local list = {}
    for key, char in pairs(data.chars) do
        local prof = char.professions[info.profession]
        if prof and Data.Include(data, key, char, tooltip) then
            local skill = tonumber(prof.skill) or 0
            local status = "skill"
            if (key == current and currentKnows) or Data.Knows(char, info.teaches) then
                status = "known"
            elseif skill >= (info.skill or 0) then
                status = "learn"
            end
            list[#list + 1] = { key = key, class = char.class, skill = skill, status = status,
                recorded = next(prof.recipes) ~= nil }
        end
    end
    table.sort(list, function(a, b)
        if a.status ~= b.status then return STATUS_ORDER[a.status] < STATUS_ORDER[b.status] end
        if a.skill ~= b.skill then return a.skill > b.skill end
        return a.key < b.key
    end)
    return list
end

-- Materials --------------------------------------------------------------------------------------

-- Usable stock per item across the account: bags, bank and mail.
function Data.Holdings(data, tooltip)
    local holdings = {}
    for key, char in pairs(data.chars) do
        if Data.Include(data, key, char, tooltip) then
            for _, where in ipairs({ "bags", "bank", "mail" }) do
                for itemID, value in pairs(char[where]) do
                    local entry = holdings[itemID]
                    if not entry then
                        entry = { total = 0, chars = {} }
                        holdings[itemID] = entry
                    end
                    entry.total = entry.total + count(value)
                    entry.chars[key] = (entry.chars[key] or 0) + count(value)
                end
            end
        end
    end
    return holdings
end

-- How many times a recipe can be made from stock (one character's, or the
-- account's when key is nil), and what is short for one craft.
function Data.Materials(recipe, holdings, key)
    if type(recipe.reagents) ~= "table" or #recipe.reagents == 0 then return nil end
    local makes, missing = math.huge, {}
    for _, need in ipairs(recipe.reagents) do
        local held = need.itemID and holdings[need.itemID]
        local have = held and (key and (held.chars[key] or 0) or held.total) or 0
        makes = math.min(makes, math.floor(have / need.count))
        if have < need.count then
            missing[#missing + 1] = { itemID = need.itemID, name = need.name, need = need.count - have }
        end
    end
    return makes, missing
end

function Data.ReagentName(need)
    if need.itemID then
        local name = text(itemInfo(need.itemID))
        if name then return name end
    end
    return need.name or (need.itemID and ("Item " .. need.itemID)) or "?"
end

-- Characters who can craft an item, each with the recipe they recorded.
function Data.Crafters(data, itemID, tooltip)
    local list = {}
    for key, profName in pairs(data.craftableBy[itemID] or {}) do
        local char = data.chars[key]
        local prof = char and char.professions[profName]
        if prof and Data.Include(data, key, char, tooltip) then
            local found
            for _, recipe in pairs(prof.recipes) do
                if recipe.itemID == itemID then
                    found = recipe
                    break
                end
            end
            list[#list + 1] = { key = key, class = char.class, profession = profName, recipe = found }
        end
    end
    table.sort(list, function(a, b) return a.key < b.key end)
    return list
end

-- Views ------------------------------------------------------------------------------------------

-- Characters as { key, data }; hidden ones only with all.
function Data.Characters(data, sortKey, current, all)
    local list = {}
    for key, char in pairs(data.chars) do
        if all or Data.Include(data, key, char) then list[#list + 1] = { key = key, data = char } end
    end
    table.sort(list, function(a, b)
        local x, y = a.data, b.data
        if sortKey == "gold" and (tonumber(x.gold) or 0) ~= (tonumber(y.gold) or 0) then
            return (tonumber(x.gold) or 0) > (tonumber(y.gold) or 0)
        elseif sortKey == "level" and (tonumber(x.level) or 0) ~= (tonumber(y.level) or 0) then
            return (tonumber(x.level) or 0) > (tonumber(y.level) or 0)
        elseif sortKey == "seen" and (tonumber(x.lastSeen) or 0) ~= (tonumber(y.lastSeen) or 0) then
            return (tonumber(x.lastSeen) or 0) > (tonumber(y.lastSeen) or 0)
        elseif (sortKey or "name") == "name" and (a.key == current) ~= (b.key == current) then
            return a.key == current
        end
        return a.key < b.key
    end)
    return list
end

function Data.TotalGold(data)
    local total = 0
    for key, char in pairs(data.chars) do
        if Data.Include(data, key, char) then total = total + (tonumber(char.gold) or 0) end
    end
    return total
end

function Data.MailGold(data)
    local total = 0
    for key, char in pairs(data.chars) do
        if Data.Include(data, key, char) then total = total + (tonumber(char.mailMoney) or 0) end
    end
    return total
end

-- Account gold change over days, from characters with an older reading.
function Data.AccountDelta(data, days)
    local total, any = 0, false
    for key, char in pairs(data.chars) do
        local delta = Data.Include(data, key, char) and Data.GoldDelta(char, days)
        if delta then total, any = total + delta, true end
    end
    return any and total or nil
end

-- The characters a view covers: all of them, or the selected one.
function Data.Scope(data, selected)
    if selected and selected ~= "ALL" and data.chars[selected] then
        return { { key = selected, data = data.chars[selected] } }, false
    end
    return Data.Characters(data, "name"), true
end

local function matches(value, filter)
    return not filter or (type(value) == "string" and value:lower():find(filter, 1, true) ~= nil)
end
Data.Matches = matches

-- Sorts by sort.key, then by name; desc flips the key.
local function sortEntries(entries, sort)
    local key, desc = sort and sort.key or "name", sort and sort.desc
    table.sort(entries, function(a, b)
        local x, y = a[key], b[key]
        if x ~= y and x ~= nil and y ~= nil and type(x) == type(y) then
            if type(x) == "string" then x, y = x:lower(), y:lower() end
            if x ~= y then
                if desc then return x > y end
                return x < y
            end
        end
        return (a.name or ""):lower() < (b.name or ""):lower()
    end)
    return entries
end
Data.SortEntries = sortEntries
Data.Sort = sortEntries

local function addBreakdown(entry, key, class, amount)
    entry.breakdown = entry.breakdown or {}
    entry.breakdown[#entry.breakdown + 1] = { key = key, class = class, amount = amount }
end

local function sortBreakdown(entry)
    if not entry.breakdown then return end
    table.sort(entry.breakdown, function(a, b)
        if a.amount ~= b.amount then return a.amount > b.amount end
        return a.key < b.key
    end)
    entry.owners = #entry.breakdown
end

function Data.Currencies(scope, filter, sort)
    local merged, entries = {}, {}
    for _, owner in ipairs(scope) do
        for id, saved in pairs(owner.data.currencies) do
            local quantity = type(saved) == "table" and tonumber(saved.quantity) or 0
            if quantity > 0 and matches(saved.name, filter) then
                local entry = merged[id]
                if not entry then
                    entry = { id = id, name = saved.name or tostring(id), icon = saved.icon, quantity = 0 }
                    merged[id] = entry
                    entries[#entries + 1] = entry
                end
                entry.quantity = entry.quantity + quantity
                addBreakdown(entry, owner.key, owner.data.class, quantity)
            end
        end
    end
    for _, entry in ipairs(entries) do sortBreakdown(entry) end
    return sortEntries(entries, sort)
end

-- location: nil for everywhere, or one of Data.LOCATIONS.
function Data.Items(scope, filter, sort, location)
    local merged, rejected, entries = {}, {}, {}
    for _, owner in ipairs(scope) do
        local counts = {}
        for _, where in ipairs(Data.LOCATIONS) do
            if not location or location == where then
                for itemID, value in pairs(owner.data[where]) do
                    local entry = merged[itemID]
                    if not entry and not rejected[itemID] then
                        local name, icon, quality = Data.ItemMeta(itemID)
                        if matches(name, filter) then
                            entry = { itemID = itemID, name = name, icon = icon, quality = quality,
                                bags = 0, bank = 0, equipped = 0, mail = 0, total = 0 }
                            merged[itemID] = entry
                            entries[#entries + 1] = entry
                        else
                            rejected[itemID] = true
                        end
                    end
                    if entry then
                        entry[where] = entry[where] + count(value)
                        entry.total = entry.total + count(value)
                        counts[itemID] = (counts[itemID] or 0) + count(value)
                    end
                end
            end
        end
        for itemID, amount in pairs(counts) do addBreakdown(merged[itemID], owner.key, owner.data.class, amount) end
    end
    for _, entry in ipairs(entries) do sortBreakdown(entry) end
    return sortEntries(entries, sort)
end

-- Profession groups with their matching recipes; a group matches when its
-- name or any of its recipes does.
function Data.Professions(scope, filter, sort)
    local groups = {}
    for _, owner in ipairs(scope) do
        for name, prof in pairs(owner.data.professions) do
            local nameMatches = matches(name, filter)
            local recipes, known = {}, 0
            for _, recipe in pairs(prof.recipes) do
                known = known + 1
                if nameMatches or matches(recipe.name, filter) then recipes[#recipes + 1] = recipe end
            end
            if nameMatches or #recipes > 0 then
                sortEntries(recipes)
                groups[#groups + 1] = {
                    id = owner.key .. ":" .. name, name = name, owner = owner.key, class = owner.data.class,
                    skill = tonumber(prof.skill) or 0, max = tonumber(prof.max) or 0, icon = prof.icon,
                    recipes = recipes, known = known, nameMatches = nameMatches, gathering = GATHERING[name] or false,
                }
            end
        end
    end
    table.sort(groups, function(a, b)
        if (a.name == Data.UNSORTED) ~= (b.name == Data.UNSORTED) then return b.name == Data.UNSORTED end
        local key = sort and sort.key or "name"
        if key == "skill" and a.skill ~= b.skill then
            if sort.desc then return a.skill > b.skill end
            return a.skill < b.skill
        end
        if a.name ~= b.name then
            if key == "name" and sort and sort.desc then return a.name > b.name end
            return a.name < b.name
        end
        return a.owner < b.owner
    end)
    return groups
end

-- Each profession once, for the account view: its characters (Data.Professions'
-- groups), best skill first, and its recipes, each once with who knows it.
function Data.ProfessionSummary(scope, filter, sort)
    local merged, entries = {}, {}
    for _, group in ipairs(Data.Professions(scope, filter)) do
        local entry = merged[group.name]
        if not entry then
            entry = { id = "ALL:" .. group.name, name = group.name, members = {}, recipes = {}, byName = {},
                gathering = group.gathering, skill = 0, max = 0, unrecorded = 0, nameMatches = group.nameMatches }
            merged[group.name] = entry
            entries[#entries + 1] = entry
        end
        entry.icon = entry.icon or group.icon
        entry.members[#entry.members + 1] = group
        group.unrecorded = group.known == 0 and not group.gathering and group.name ~= Data.UNSORTED
        if group.unrecorded then entry.unrecorded = entry.unrecorded + 1 end
        for _, recipe in ipairs(group.recipes) do
            -- Characters may record a recipe under different IDs, so names decide.
            local key = type(recipe.name) == "string" and recipe.name:lower() or recipe
            local known = entry.byName[key]
            if not known then
                known = { name = recipe.name, recipe = recipe, knownBy = {} }
                entry.byName[key] = known
                entry.recipes[#entry.recipes + 1] = known
            elseif type(known.recipe.reagents) ~= "table" or #known.recipe.reagents == 0 then
                known.recipe = recipe
            end
            known.knownBy[#known.knownBy + 1] = { key = group.owner, class = group.class }
        end
    end
    for _, entry in ipairs(entries) do
        table.sort(entry.members, function(a, b)
            if a.skill ~= b.skill then return a.skill > b.skill end
            return a.owner < b.owner
        end)
        entry.skill, entry.max = entry.members[1].skill, entry.members[1].max
        sortEntries(entry.recipes)
    end
    sortEntries(entries, sort)
    -- Recipes of no known profession go last.
    for i, entry in ipairs(entries) do
        if entry.name == Data.UNSORTED then
            entries[#entries + 1] = table.remove(entries, i)
            break
        end
    end
    return entries
end

-- Recipe items held anywhere on the account, with who can learn each.
function Data.RecipeItems(data, filter, sort, current, learnableOnly)
    local merged, entries = {}, {}
    for key, char in pairs(data.chars) do
        if Data.Include(data, key, char) then
            for _, where in ipairs({ "bags", "bank", "mail" }) do
                for itemID, value in pairs(char[where]) do
                    local info = Data.IsRecipeItem(itemID) and Data.RecipeInfo(data, itemID)
                    if info then
                        local entry = merged[itemID]
                        if not entry then
                            local name, icon, quality = Data.ItemMeta(itemID)
                            entry = { itemID = itemID, name = name, icon = icon, quality = quality, info = info,
                                profession = info.profession, skill = info.skill or 0, holders = {}, held = 0 }
                            merged[itemID] = entry
                        end
                        entry.holders[key] = (entry.holders[key] or 0) + count(value)
                    end
                end
            end
        end
    end
    for _, entry in pairs(merged) do
        entry.learners = Data.Learners(data, entry.info, current)
        entry.learnable = 0
        for _, learner in ipairs(entry.learners) do
            if learner.status == "learn" then entry.learnable = entry.learnable + 1 end
        end
        for _ in pairs(entry.holders) do entry.held = entry.held + 1 end
        if (matches(entry.name, filter) or matches(entry.profession, filter))
            and (not learnableOnly or entry.learnable > 0) then
            entries[#entries + 1] = entry
        end
    end
    return sortEntries(entries, sort)
end

-- One row per character for the overview.
function Data.Roster(data, filter, sort, current)
    local entries = {}
    for key, char in pairs(data.chars) do
        local profs, unrecorded = {}, {}
        for name, prof in pairs(char.professions) do
            if name ~= Data.UNSORTED then
                profs[#profs + 1] = { name = name, skill = tonumber(prof.skill) or 0 }
                if not GATHERING[name] and not next(prof.recipes) then unrecorded[#unrecorded + 1] = name end
            end
        end
        table.sort(profs, function(a, b)
            if a.skill ~= b.skill then return a.skill > b.skill end
            return a.name < b.name
        end)
        table.sort(unrecorded)
        local labels, primary = {}, {}
        for _, prof in ipairs(profs) do
            labels[#labels + 1] = prof.name .. " " .. prof.skill
            if not SECONDARY[prof.name] then primary[#primary + 1] = labels[#labels] end
        end
        local slots = char.bagSlots
        local free = type(slots) == "table" and tonumber(slots.total) and tonumber(slots.used)
            and (slots.total - slots.used) or -1
        local entry = {
            key = key, name = key, data = char, class = char.class, level = tonumber(char.level) or 0,
            hidden = Data.IsHidden(data, key), rested = Data.Rested(char, key == current) or -1,
            location = char.zone or "", gold = tonumber(char.gold) or 0, seen = tonumber(char.lastSeen) or 0,
            current = key == current, professions = table.concat(labels, ", "), unrecorded = unrecorded,
            primary = #primary > 0 and table.concat(primary, ", ") or nil,
            free = free, lowBags = free >= 0 and free <= Data.LOW_BAG_SLOTS, week = Data.GoldDelta(char, 7),
        }
        entry.weekSort = entry.week or 0
        if matches(key, filter) or matches(entry.professions, filter) then entries[#entries + 1] = entry end
    end
    return sortEntries(entries, sort or { key = "name" })
end

-- Who holds an item and where, and who can craft it, for item tooltips.
-- everyone: also characters the tooltip settings leave out (never hidden ones).
function Data.ItemOwners(data, itemID, everyone)
    local owners, total = {}, 0
    for key, char in pairs(data.chars) do
        if Data.Include(data, key, char, not everyone) then
            local owner = { key = key, class = char.class, total = 0 }
            for _, where in ipairs(Data.LOCATIONS) do
                owner[where] = count(char[where][itemID])
                owner.total = owner.total + owner[where]
            end
            if owner.total > 0 then
                total = total + owner.total
                owners[#owners + 1] = owner
            end
        end
    end
    table.sort(owners, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        return a.key < b.key
    end)
    return owners, total, Data.Crafters(data, itemID, true)
end

-- Lockouts by instance and difficulty; raids also list characters at the
-- level cap still free this reset.
function Data.Lockouts(scope, filter, sort)
    local merged, entries, time0 = {}, {}, now()
    for _, owner in ipairs(scope) do
        for _, lock in ipairs(owner.data.lockouts) do
            if type(lock) == "table" and (tonumber(lock.resetAt) or 0) > time0 and matches(lock.name, filter) then
                local id = lock.name .. "|" .. (lock.difficulty or "")
                local entry = merged[id]
                if not entry then
                    entry = { id = id, name = lock.name, difficulty = lock.difficulty, raid = lock.raid,
                        resetAt = lock.resetAt, saved = {} }
                    merged[id] = entry
                    entries[#entries + 1] = entry
                end
                entry.resetAt = math.min(entry.resetAt, lock.resetAt)
                entry.saved[#entry.saved + 1] = { key = owner.key, class = owner.data.class,
                    progress = lock.progress or 0, encounters = lock.encounters or 0 }
            end
        end
    end
    for _, entry in ipairs(entries) do
        table.sort(entry.saved, function(a, b) return a.key < b.key end)
        entry.count, entry.free = #entry.saved, {}
        if entry.raid then
            local saved = {}
            for _, s in ipairs(entry.saved) do saved[s.key] = true end
            for _, owner in ipairs(scope) do
                if owner.data.maxLevel and not saved[owner.key] then
                    entry.free[#entry.free + 1] = { key = owner.key, class = owner.data.class }
                end
            end
        end
        entry.reset = entry.resetAt - time0
    end
    return sortEntries(entries, sort)
end

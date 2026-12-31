-- M12: AuroBags. The window on Blizzard's item button template (bag frames
-- carry the bag ID, buttons the slot), following Blizzard's open state and
-- AuroBags' own toggle, the panel's bagToggle, compact and collapsed
-- layouts, orders, groups, bag roles, upgrade arrows, other characters, search (Blizzard's and keywords), tabs and saved
-- tabs, cues, the bag bar and footer, junk marking, protecting and selling
-- (fail closed), sorting, the combat freeze, moving, repair, and everything
-- given back when AuroBags turns off.
--
-- Blizzard frames are guarded: a field written onto one fails the test.
-- Usage: lua dev/tests/bags.lua
local client = dofile("dev/tests/support/client.lua")
local unpack = table.unpack or unpack

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
env.GetUnitName = function() return "Test Character" end
local state = {
    combat = false, errors = {}, output = {}, writes = {}, timers = {}, now = 100,
    open = false, search = nil, sorted = 0, rightToLeft = nil, used = {}, cursor = nil, cleared = 0,
    tickers = {}, starts = {}, done = {}, questError = {}, newItems = {}, removedNew = {}, bagCalls = {},
}
env.print = function(message) state.output[#state.output + 1] = message end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return state.now end
local function timer(fn)
    local t = { fn = fn }
    function t:Cancel() self.cancelled = true end
    state.timers[#state.timers + 1] = t
    return t
end
env.C_Timer = {
    After = function(_, fn) timer(fn) end,
    NewTimer = function(_, fn) return timer(fn) end,
    NewTicker = function(_, fn)
        local t = timer(fn)
        t.ticker = true
        state.tickers[#state.tickers + 1] = t
        return t
    end,
}
local function runTimers()
    for _ = 1, 50 do
        local due = state.timers
        if #due == 0 then return end
        state.timers = {}
        for _, t in ipairs(due) do
            if not t.cancelled and not t.ticker then t.fn() end
        end
    end
end
env.hooksecurefunc = function(object, method, hook)
    if type(object) == "string" then object, method, hook = env, object, method end
    local original = object[method]
    rawset(object, method, function(...)
        local result = { original(...) }
        hook(...)
        return unpack(result)
    end)
end

-- The bags ----------------------------------------------------------------------------------------
-- Backpack 16 slots, bag 1 a 10-slot bag, bag 2 a 6-slot herb bag, bags 3
-- and 4 empty slots, the keyring 4 slots.

env.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4
env.KEYRING_CONTAINER = -1
local ITEMS = {
    [100] = { name = "Rusty Sword", class = 2, subclass = 7, equipLoc = "INVTYPE_WEAPON", level = 55, price = 120, bind = 2 },
    [200] = { name = "Healing Potion", class = 0, subclass = 1, equipLoc = "", price = 25 },
    [300] = { name = "Broken Tooth", class = 15, subclass = 0, equipLoc = "", price = 7 },
    [400] = { name = "Linen Cloth", class = 7, subclass = 5, equipLoc = "", price = 3 },
    [500] = { name = "Quest Letter", class = 12, subclass = 0, equipLoc = "", price = 0 },
    [600] = { name = "Peacebloom", class = 7, subclass = 9, equipLoc = "", price = 1 },
    [700] = { name = "Fine Cloak", class = 4, subclass = 1, equipLoc = "INVTYPE_CLOAK", level = 40, price = 300 },
    [800] = { name = "Grey Shard", class = 15, subclass = 0, equipLoc = "", price = 2 },
}
local QUALITY = { [100] = 3, [200] = 1, [300] = 0, [400] = 1, [500] = 1, [600] = 1, [700] = 2, [800] = 0 }
local function item(itemID, count)
    return { itemID = itemID, iconFileID = "icon" .. itemID, stackCount = count or 1, quality = QUALITY[itemID],
        hyperlink = "|cff|Hitem:" .. itemID .. "::|h[" .. ITEMS[itemID].name .. "]|h|r", isLocked = false,
        hasNoValue = ITEMS[itemID].price == 0, isBound = false }
end
state.bags = {
    [0] = { size = 16, family = 0, slots = { [1] = item(300), [2] = item(200, 5), [4] = item(100), [5] = item(500) } },
    [1] = { size = 10, family = 0, slots = { [3] = item(400, 20), [7] = item(700) } },
    [2] = { size = 6, family = 0x20, slots = { [1] = item(600, 12) } },
    [3] = { size = 0, family = 0, slots = {} },
    [4] = { size = 0, family = 0, slots = {} },
    [-1] = { size = 4, family = 0, slots = {} },
}
local function bag(id) return state.bags[id] or { size = 0, family = 0, slots = {} } end
local function copy(t)
    if type(t) ~= "table" then return t end
    local r = {}
    for k, v in pairs(t) do r[k] = v end
    return r
end
env.C_Container = {
    GetContainerNumSlots = function(id) return bag(id).size end,
    GetContainerNumFreeSlots = function(id)
        local free = bag(id).size
        for _ in pairs(bag(id).slots) do free = free - 1 end
        return free, bag(id).family
    end,
    GetContainerItemInfo = function(id, slot) return copy(bag(id).slots[slot]) end,
    GetContainerItemQuestInfo = function(id, slot)
        local key = id .. ":" .. slot
        if state.questError[key] then error("quest state unavailable") end
        local info = bag(id).slots[slot]
        if info and state.starts[info.itemID] then
            return { isQuestItem = false, questID = state.starts[info.itemID], isActive = state.onQuest == true }
        end
        if info and info.itemID == 500 then
            return { isQuestItem = true, questID = not state.collected and 42 or nil, isActive = true }
        end
        return { isQuestItem = false }
    end,
    GetContainerItemCooldown = function() return 0, 0, 1 end,
    GetContainerItemEquipmentSetInfo = function(id, slot)
        local info = bag(id).slots[slot]
        if info and info.itemID == 100 then return true, "Tank, PvP" end
        return false, ""
    end,
    SetItemSearch = function(text)
        state.search = text
        for _, b in pairs(state.bags) do
            for _, info in pairs(b.slots) do
                info.isFiltered = text ~= "" and not ITEMS[info.itemID].name:lower():find(text:lower(), 1, true)
            end
        end
    end,
    SortBags = function() state.sorted = state.sorted + 1 end,
    SetSortBagsRightToLeft = function(value) state.rightToLeft = value end,
    UseContainerItem = function(id, slot, _, bankType)
        state.used[#state.used + 1] = id .. ":" .. slot .. (bankType and ("@" .. bankType) or "")
        if state.refuseSale then return end
        bag(id).slots[slot] = nil
    end,
    ContainerIDToInventoryID = function(id) return 30 + id end,
    GetBagName = function(id) return "Bag " .. id end,
}
-- Quest 77 is what state.starts gives an item to start.
env.C_QuestLog = {
    IsQuestFlaggedCompleted = function(id) return state.done[id] == true or id == 77 and state.questDone == true end,
    IsOnQuest = function(id) return id == 77 and state.onQuest == true end,
    IsRepeatableQuest = function(id) return id == 77 and state.repeatable == true end,
}
env.Enum = env.Enum or {}
env.Enum.TooltipDataType = env.Enum.TooltipDataType or { Item = 0 }
env.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) state.itemTooltip = fn end }
env.C_Item = {
    GetItemInfoInstant = function(id)
        local data = ITEMS[id]
        if not data then return nil end
        return id, nil, nil, data.equipLoc, "icon" .. id, data.class, data.subclass
    end,
    GetItemInfo = function(id)
        if type(id) == "string" then id = tonumber(id:match("item:(%d+)")) end
        local data = ITEMS[id]
        if not data then return nil end
        return data.name, nil, QUALITY[id], data.level, nil, nil, nil, nil, data.equipLoc, nil, data.price, data.class,
            data.subclass, data.bind
    end,
    GetDetailedItemLevelInfo = function(link)
        local data = ITEMS[tonumber(link:match("item:(%d+)"))]
        return data and data.level
    end,
}
-- Stats by item; items without an entry list none.
state.stats = {}
env.C_Item.GetItemStats = function(link) return state.stats[tonumber(link:match("item:(%d+)"))] or {} end
env.C_NewItems = {
    IsNewItem = function(id, slot) return state.newItems[id .. ":" .. slot] == true end,
    RemoveNewItem = function(id, slot) state.removedNew[#state.removedNew + 1] = id .. ":" .. slot end,
}
env.GetCursorInfo = function()
    if state.cursor then return "item", state.cursor, "|Hitem:" .. state.cursor .. "|h[Cursor Item]|h" end
end
env.ClearCursor = function() state.cursor = nil; state.cleared = state.cleared + 1 end
env.CursorHasItem = function() return state.cursor ~= nil end
env.PickupBagFromSlot = function(slot) state.bagCalls[#state.bagCalls + 1] = "pickup:" .. slot end
env.PutItemInBag = function(slot) state.bagCalls[#state.bagCalls + 1] = "put:" .. slot end
env.GetInventoryItemTexture = function(_, slot) return slot <= 32 and ("bagicon" .. slot) or nil end
env.GetMoney = function() return 123456 end
env.date = os.date
-- Worn gear by slot, the player's class and level (upgrade arrows).
state.worn = { [15] = "|Hitem:910::|h[Old Cloak]|h", [16] = "|Hitem:920::|h[Old Sword]|h" }
ITEMS[910] = { name = "Old Cloak", class = 4, subclass = 1, equipLoc = "INVTYPE_CLOAK", level = 30, price = 1 }
ITEMS[920] = { name = "Old Sword", class = 2, subclass = 7, equipLoc = "INVTYPE_WEAPON", level = 50, price = 1 }
ITEMS[930] = { name = "Big Staff", class = 2, subclass = 10, equipLoc = "INVTYPE_2HWEAPON", level = 60, price = 1 }
ITEMS[940] = { name = "Plate Helm", class = 4, subclass = 4, equipLoc = "INVTYPE_HEAD", level = 70, price = 1 }
ITEMS[950] = { name = "Twill Pants", class = 4, subclass = 1, equipLoc = "INVTYPE_LEGS", level = 59, price = 1 }
ITEMS[960] = { name = "Fine Leggings", class = 4, subclass = 2, equipLoc = "INVTYPE_LEGS", level = 55, price = 1 }
ITEMS[970] = { name = "Hide Pants", class = 4, subclass = 2, equipLoc = "INVTYPE_LEGS", level = 59, price = 1 }
env.GetInventoryItemLink = function(_, slot) return state.worn[slot] end
env.UnitClass = function() return "Mage", "MAGE" end
env.UnitLevel = function() return 60 end
env.C_AddOns = { IsAddOnLoaded = function() return false end }

-- Blizzard's bag functions: one open flag for every bag, as the combined bag
-- does; each call is counted so the test can see AuroBags never calls them.
local blizzardCalls = 0
env.IsBagOpen = function() return state.open end
env.ToggleAllBags = function() blizzardCalls = blizzardCalls + 1; state.open = not state.open end
env.ToggleBackpack = function() blizzardCalls = blizzardCalls + 1; state.open = not state.open end
env.OpenAllBags = function() blizzardCalls = blizzardCalls + 1; state.open = true end
env.CloseAllBags = function(frame)
    blizzardCalls = blizzardCalls + 1
    if frame and frame ~= state.opener then return false end
    state.open = false
    return true
end

local created = client.install(env, {
    onCreate = function(frame, kind, _, _, template)
        if template == "ContainerFrameItemButtonTemplate" then
            -- The template's own art, as Blizzard's XML gives it.
            local art = { client.widget("Texture", nil, frame), client.widget("Texture", nil, frame) }
            rawset(frame, "GetRegions", function() return unpack(art) end)
            rawset(frame, "templateArt", art)
            state.guardItem(frame)
        end
    end,
})
client.methods.SetWordWrap = function() end
client.methods.SetFrameStrata = function(self, strata) self.strata = strata end
client.methods.SetAlpha = function(self, value) self.alpha = value end
client.methods.GetAlpha = function(self) return self.alpha or 1 end
client.methods.SetID = function(self, id) self.id = id end
client.methods.GetID = function(self) return self.id or 0 end
client.methods.SetDesaturated = function(self, value) self.desaturated = value end
client.methods.SetCooldown = function(self, start, duration) self.cooldown = { start, duration } end
client.methods.Clear = function(self) self.cooldown = nil end

-- Guarded Blizzard frames: AuroBags changes them only through their methods.
local mockFields = { rotation = true, thickness = true, startPoint = true, endPoint = true, parent = true, hidden = true, points = true, point = true, events = true, scripts = true,
    width = true, height = true, scale = true, alpha = true, level = true, text = true, strata = true,
    texture = true, allPoints = true, enabled = true, font = true, id = true, cooldown = true, desaturated = true,
    moving = true, sizing = true, mouseOver = true, vertexColor = true, colorTexture = true, textColor = true,
    texCoord = true, attributes = true }
local function guard(frame, label)
    local base = getmetatable(frame)
    setmetatable(frame, { __index = base.__index, __newindex = function(t, key, value)
        if not mockFields[key] then state.writes[#state.writes + 1] = label .. "." .. tostring(key) end
        rawset(t, key, value)
    end })
    return frame
end
local function noWrites(where)
    assert(#state.writes == 0, where .. ": AuroBags wrote to a frame it does not own: "
        .. table.concat(state.writes, ", "))
end
-- Item buttons are Blizzard's template: guarded from the moment they exist.
state.guardItem = function(frame) guard(frame, "ItemButton") end
local UIParent = env.UIParent
local blizzardBags = {}
for i = 1, 13 do
    local frame = guard(client.widget("Frame", "ContainerFrame" .. i, UIParent), "ContainerFrame" .. i)
    env["ContainerFrame" .. i] = frame
    blizzardBags[#blizzardBags + 1] = frame
end
for _, name in ipairs({ "ContainerFrameCombinedBags", "ContainerFrameContainer", "ContainerFrameSettingsDropdown" }) do
    local frame = guard(client.widget("Frame", name, UIParent), name)
    env[name] = frame
    blizzardBags[#blizzardBags + 1] = frame
end

local libs = dofile("dev/tests/support/libs.lua")(env)
env.LibStub = libs.LibStub

-- AuroEngine and AuroBags ---------------------------------------------------------------------------

local function load(path, addon, namespace)
    local chunk
    if setfenv then
        chunk = assert(loadfile(path))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile(path, "t", env))
    end
    chunk(addon, namespace)
end
local engine, bags = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
env.AuroEngine = env.AuroEngine or engine
for _, file in ipairs({ "Model", "Upgrades", "Leftovers", "Slot", "Filters", "Groups", "Roles", "Menu", "GroupPanel", "Window", "Actions",
    "Bank", "Transfer", "Others", "Core" }) do
    load("AuroBags/" .. file .. ".lua", "AuroBags", bags)
end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
runTimers()
local function fire(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
    runTimers()
end
local function set(key, value)
    local ok, failure = engine:SetOption("AuroBags", key, value)
    assert(ok, failure)
    runTimers()
end
local function hasOutput(fragment)
    for _, line in ipairs(state.output) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end
local function command(text) env.SlashCmdList.AUROENGINE("bags " .. text) runTimers() end
local function blizzard(name, ...) env[name](...) runTimers() end
local function window() return env.AuroBagsFrame end
local function shown() return window() ~= nil and window():IsShown() end
local function part(i) return bags.parts[window().slots[i]] end
local function itemButtons()
    local list = {}
    for _, frame in ipairs(created) do
        if frame.template == "ContainerFrameItemButtonTemplate" then list[#list + 1] = frame end
    end
    return list
end
local function shownIDs()
    local ids = {}
    for i = 1, window().slotCount do
        local info = part(i).info
        ids[#ids + 1] = info and info.itemID or 0
    end
    return ids
end

-- Off -----------------------------------------------------------------------------------------

assert(#state.errors == 0, state.errors[1])
assert(env.AuroBags == bags and bags.db, "AuroBags is set up")
assert(not engine:IsModuleEnabled("AuroBags"), "off until turned on")
assert(env.ContainerFrame1.parent == UIParent, "Blizzard's bags untouched while off")
assert(engine.Layout:GetShared("bagToggle") == nil)
assert(#bags.BAGS == 5 and bags.BAGS[1] == 0 and bags.BAGS[5] == 4, "backpack and four bags")

-- On -----------------------------------------------------------------------------------------

assert(engine:SetModuleEnabled("AuroBags", true))
runTimers()
assert(bags.active, "on")
assert(bags.db.group == "kind" and bags.db.packGroups and window().groupBreaks, "grouped by kind by default")
set("group", "none")
set("packGroups", false)
local selfTest = dofile("dev/tests/support/selftest.lua")
assert(selfTest(engine, "AuroBags") == "pass The bag window is built.", "the module check")
for _, frame in ipairs(blizzardBags) do
    assert(frame.parent == engine.Cleaner.hiddenParent, frame.name .. " parked")
end
assert(type(engine.Layout:GetShared("bagToggle")) == "function", "bagToggle published")
assert(not shown(), "the window waits for the bags to open")
assert(#itemButtons() == 32, "the buttons are built at once, so a first open in combat has them")
noWrites("on")

-- Blizzard's toggle opens the window (BAG-01).
blizzard("ToggleAllBags")
assert(shown(), "the window follows Blizzard's open state")
assert(blizzardCalls == 1, "only the player's own call")
-- 16 + 10 + 6 slots; bags 3 and 4 are empty slots; the keyring is off.
assert(window().slotCount == 32, "every slot of every bag: " .. tostring(window().slotCount))
assert(#itemButtons() == 32)
-- Compact: items first in bag order, then the empty slots.
local ids = shownIDs()
assert(ids[1] == 300 and ids[2] == 200 and ids[3] == 100 and ids[4] == 500 and ids[5] == 400 and ids[6] == 700
    and ids[7] == 600 and ids[8] == 0, table.concat(ids, ","))
-- Buttons find their bag through their parent and their slot through their ID.
local first = window().slots[1]
assert(first.template == "ContainerFrameItemButtonTemplate" and first.kind == "ItemButton")
assert(first:GetID() == 1 and first:GetParent():GetID() == 0, "backpack slot 1")
local herb = window().slots[7]
assert(herb:GetID() == 1 and herb:GetParent():GetID() == 2, "herb bag slot 1")
assert(first.templateArt[1].alpha == 0 and first.templateArt[2].alpha == 0, "the template's art is faded")

-- Cues (BAG-05).
assert(part(1).junk.hidden == false, "poor item shows the junk coin")
assert(part(3).level.text == "55", "weapon item level: " .. tostring(part(3).level.text))
assert(part(2).level.text == "", "no level on a potion")
assert(part(2).count.text == "5", "stack count")
assert(part(4).quest.hidden == false, "quest item marked")
assert(part(7).tint.hidden == false, "herb bag slots are tinted")
local herbEmpty
for i = 8, 32 do
    if part(i).bag == 2 then herbEmpty = part(i) break end
end
assert(herbEmpty and herbEmpty.mark.text == "H", "empty herb slots carry the kind mark")
-- Equipment set markers (BAG-13).
assert(part(3).set.hidden == false and part(2).set.hidden == true, "the set item is marked")
assert(bags.EquipmentSets(0, 4) == "Tank, PvP" and bags.EquipmentSets(0, 2) == nil)
assert(engine:SetOption("AuroBags", "setMarkers", false))
assert(part(3).set.hidden == true, "the marker follows its setting")
assert(engine:SetOption("AuroBags", "setMarkers", true))
assert(part(3).set.hidden == false)
assert(herbEmpty.set.hidden == true, "no marker on empty slots")
-- Items in a special bag (BAG-19): a bar and the bag's letter.
assert(part(7).bagMark.hidden == false and part(7).mark.text == "H", "the herb in the herb bag is marked")
assert(part(2).bagMark.hidden and part(2).mark.text == "", "not in a normal bag")
assert(herbEmpty.bagMark.hidden, "an empty special slot has its tint instead")
set("bagMarks", false)
assert(part(7).bagMark.hidden and part(7).mark.text == "", "the switch")
set("bagMarks", true)
-- Family 0: the reagent bag is known by its slot, others by their item.
assert(bags.BagKind(1) == nil and bags.BagKind(0) == nil, "normal bags")
assert(bags.BagKind(5).kind == "reagent", "bag 5 is the reagent bag")
ITEMS[2000] = { name = "Mining Sack", class = 1, subclass = 6, equipLoc = "INVTYPE_BAG", price = 1 }
ITEMS[2001] = { name = "Quiver", class = 11, subclass = 2, equipLoc = "INVTYPE_BAG", price = 1 }
ITEMS[2002] = { name = "Plain Bag", class = 1, subclass = 0, equipLoc = "INVTYPE_BAG", price = 1 }
local equipped, professionBag, realID = 2000, false, env.GetInventoryItemID
env.GetInventoryItemID = function(_, slot) if slot == 31 then return equipped end end
env.IsInventoryItemProfessionBag = function(_, slot) return slot == 31 and professionBag end
assert(bags.BagKind(1).label == "Mining bag")
equipped = 2001
assert(bags.BagKind(1).kind == "ammo")
equipped = 2002
assert(bags.BagKind(1) == nil, "a plain bag")
professionBag = true
assert(bags.BagKind(1).kind == "profession", "Blizzard's own check")
env.GetInventoryItemID, env.IsInventoryItemProfessionBag = realID, nil
-- The theme's bull behind empty slots only.
local wasTheme = engine.Appearance:Get(nil, "theme")
assert(engine.Appearance:Set(nil, "theme", "aurochs"))
assert(herbEmpty.slotArt.texture == "bagicon32" and not herbEmpty.slotArt.hidden, "the herb bag's picture")
set("bagTypeArt", false)
assert(not herbEmpty.slotArt.hidden and herbEmpty.slotArt.texture == engine.Theme.SLOT and part(2).slotArt.hidden)
assert(engine.Appearance:Set(nil, "slotArt", false) and herbEmpty.slotArt.hidden, "the switch")
assert(engine.Appearance:Set(nil, "slotArt", true) and not herbEmpty.slotArt.hidden)
assert(engine.Appearance:Set(nil, "theme", "flat") and herbEmpty.slotArt.hidden, "none in Flat")
set("bagTypeArt", true)
assert(herbEmpty.slotArt.texture == "bagicon32" and not herbEmpty.slotArt.hidden, "the picture shows in either theme")
assert(engine.Appearance:Set(nil, "theme", wasTheme))
noWrites("cues")

-- Footer (BAG-06): general-purpose space only, item count, money.
assert(window().free.text == "20/26 free +5 special", window().free.text)
assert(window().items.text == "41 items", window().items.text)
assert(window().money.text:find("12g", 1, true), "money: " .. tostring(window().money.text))
-- The bag bar: hover lights one bag.
local barButton = window().bagBar.buttons[2]
assert(barButton.icon.texture == "bagicon31", "bag 1's icon")
barButton.button.scripts.OnEnter(barButton.button)
assert(part(5).dim.hidden == false or part(5).bag == 1, "slots of other bags dim")
assert(part(1).dim.hidden == false and part(5).dim.hidden == true, "bag 1 lit, the backpack dimmed")
barButton.button.scripts.OnLeave(barButton.button)
assert(part(1).dim.hidden == true, "hover ends")
barButton.button:Click()
assert(state.bagCalls[1] == "pickup:31", "a click picks up the bag")
state.combat = true
barButton.button:Click()
assert(#state.bagCalls == 1, "not in combat")
state.combat = false

-- Search (BAG-02) --------------------------------------------------------------------------------

window().search:SetText("potion")
assert(state.search == "potion", "plain words use Blizzard's search")
assert(part(2).dim.hidden == true and part(1).dim.hidden == false, "the rest dims")
assert(part(8).dim.hidden == false, "empty slots dim while searching")
window().search:SetText("gear")
assert(state.search == "", "keywords clear Blizzard's search")
assert(part(3).dim.hidden == true and part(6).dim.hidden == true and part(2).dim.hidden == false, "gear")
window().search:SetText("rare+")
assert(part(3).dim.hidden == true and part(6).dim.hidden == false, "rare and better")
window().search:SetText("ilvl>50")
assert(part(3).dim.hidden == true and part(6).dim.hidden == false, "item level above 50")
window().search:SetText("ilvl30-45")
assert(part(6).dim.hidden == true and part(3).dim.hidden == false, "item level range")
window().search:SetText("junk")
assert(part(1).dim.hidden == true and part(2).dim.hidden == false, "junk")
window().search:SetText("quest")
assert(part(4).dim.hidden == true, "quest items")
window().search:SetText("boe")
assert(part(3).dim.hidden == true and part(6).dim.hidden == false, "bind on equip")
window().search:SetText("set")
assert(part(3).dim.hidden == true and part(6).dim.hidden == false, "equipment set items")
window().search:SetText("trade cloth")
assert(part(5).dim.hidden == true and part(7).dim.hidden == false, "keyword and name together")
window().search:SetText("")
assert(part(1).dim.hidden == true and part(8).dim.hidden == true, "search cleared")
assert(bags.ParseQuery("gear sword").keywords and #bags.ParseQuery("gear sword").words == 1)

-- Tabs (BAG-03) ----------------------------------------------------------------------------------

local tabBar = window().tabBar
bags:SelectTab("junk")
assert(window().slotCount == 1 and part(1).info.itemID == 300, "the Junk tab shows only junk")
bags:SelectTab("gear")
assert(window().slotCount == 2, "gear")
bags:SelectTab("all")
assert(window().slotCount == 32)
-- "+" keeps a search as a tab.
local plus = tabBar.buttons[#bags:Tabs() + 1]
window().search:SetText("cloth")
plus:Click()
assert(bags.db.customTabs[1] and bags.db.customTabs[1].query == "cloth", "saved search")
assert(bags.activeTab == "custom1" and window().slotCount == 1, "and selected")
assert(window().search:GetText() == "", "the search moves into the tab")
local saved = tabBar.buttons[#bags.BUILTIN_TABS + 1]
saved:Click("RightButton")
assert(#bags.db.customTabs == 0 and bags.activeTab == "all", "right-click removes a saved tab")
plus:Click()
assert(hasOutput("type a search first"), "no empty tabs")
-- Removing an earlier saved tab keeps the chosen one.
bags:AddTab("cloth"); bags:AddTab("potion"); bags:AddTab("sword")
bags:SelectTab("custom2")
assert(bags:RemoveTab(1) and bags.activeTab == "custom1" and bags:FindTab("custom1").query == "potion")
assert(bags:RemoveTab(1) and bags.activeTab == "all", "removing the chosen one goes back to All")
bags:RemoveTab(1)
bags:Rebuild()
assert(window().slotCount == 32)
-- In combat a tab change shows on the tab bar at once; the slots follow after.
state.combat = true
bags:SelectTab("junk")
assert(window().slotCount == 32 and bags.rebuildPending, "the slots hold still: " .. tostring(window().slotCount) .. " " .. tostring(bags.rebuildPending))
state.combat = false
fire("PLAYER_REGEN_ENABLED")
assert(window().slotCount == 1)
bags:SelectTab("all")
set("tabs", false)
assert(tabBar.hidden, "tabs can be turned off")
set("tabs", true)

-- Layouts (BAG-04) -------------------------------------------------------------------------------

set("collapseEmpty", true)
assert(window().slotCount == 9, "items, one general and one herb empty slot: " .. window().slotCount)
assert(part(8).count.text == "20" and part(9).count.text == "5", "free counts on the folded slots")
set("collapseEmpty", false)
set("order", "type")
ids = shownIDs()
assert(ids[1] == 100 and ids[2] == 700 and ids[3] == 200 and ids[4] == 400 and ids[5] == 600
    and ids[6] == 500 and ids[7] == 300, "by type, junk last: " .. table.concat(ids, ","))
-- The other orders.
set("order", "quality")
ids = shownIDs()
assert(ids[1] == 100 and ids[2] == 700 and ids[7] == 300, "best quality first: " .. table.concat(ids, ","))
set("order", "level")
ids = shownIDs()
assert(ids[1] == 100 and ids[2] == 700 and ids[3] == 200, "highest item level first: " .. table.concat(ids, ","))
set("order", "name")
ids = shownIDs()
assert(table.concat(ids, ",", 1, 7) == "300,700,200,400,600,500,100", "by name: " .. table.concat(ids, ","))

-- Groups by kind (BAG-14): headings, each group on its own row, the order inside.
local function labels()
    local list = {}
    for _, heading in ipairs(window().headings) do
        if heading:IsShown() then list[#list + 1] = heading.label.text end
    end
    return table.concat(list, ",")
end
local function headingOf(text)
    for _, heading in ipairs(window().headings) do
        if heading:IsShown() and heading.label.text == text then return heading end
    end
    error("no heading " .. text)
end
set("order", "type")
set("group", "kind")
ids = shownIDs()
assert(table.concat(ids, ",", 1, 7) == "100,700,200,400,600,500,300", "by kind: " .. table.concat(ids, ","))
assert(labels() == "Equipment,Consumables,Trade goods,Quest,Junk,Empty", labels())
do
    local px = engine.Pixel
    local size, step, heading = px:Px(36), px:Px(36) + px:Px(2), px:Px(11 + 6)
    local function at(i)
        local _, _, _, x, y = unpack(window().slots[i].point)
        return x, y
    end
    local x1, y1 = at(1)
    local x3, y3 = at(3)
    assert(x1 == 0 and y1 == -heading, "the first heading above the first row")
    assert(x3 == 0 and math.abs(y3 + (heading * 2 + step)) < 0.01, "a new group starts a new row: " .. y3)
    -- Side by side: Equipment (2 slots) and Consumables share the first row, one column apart.
    local tall = window():GetHeight()
    set("packGroups", true)
    x3, y3 = at(3)
    assert(x3 >= 3 * step and y3 == y1, "small groups share a row: " .. x3 .. "," .. y3)
    assert(window():GetHeight() < tall, "and the window is shorter")
    for i = 1, window().slotCount do
        local x = at(i)
        assert(x + size <= 10 * step, "inside the grid")
        for j = i + 1, window().slotCount do
            local xi, yi = at(i)
            local xj, yj = at(j)
            assert(xi ~= xj or yi ~= yj, "no two slots in one place")
        end
    end
    set("packGroups", false)
end
-- Name order inside a group.
set("order", "name")
ids = shownIDs()
assert(ids[1] == 700 and ids[2] == 100, "Fine Cloak before Rusty Sword, both Equipment")
set("order", "type")

-- Food has a group of its own: by subclass, or by the game's Food spell.
ITEMS[200].subclass = 5
assert(bags.IsFood(item(200)) == true or bags.ItemClass(item(200)).subclass == 1, "cached class")
ITEMS[210] = { name = "Tough Bread", class = 0, subclass = 5, equipLoc = "", price = 1 }
ITEMS[220] = { name = "Spring Water", class = 0, subclass = 0, equipLoc = "", price = 1 }
QUALITY[210], QUALITY[220] = 1, 1
ITEMS[200].subclass = 1
env.C_Item.GetItemSpell = function(id) if id == 220 then return "Drink", 430 elseif id == 200 then return "Heal", 1 end end
env.C_Spell = { GetSpellName = function(id) return id == 433 and "Food" or id == 430 and "Drink" or nil end }
assert(bags.IsFood(item(210)) and bags.IsFood(item(220)) and not bags.IsFood(item(200)) and not bags.IsFood(item(100)))
state.bags[0].slots[7] = item(210)
fire("BAG_UPDATE_DELAYED")
assert(labels() == "Equipment,Food and drink,Consumables,Trade goods,Quest,Junk,Empty", labels())
assert(bags.MatchesQuery(bags.ParseQuery("food"), item(210)), "the food keyword")
state.bags[0].slots[7] = nil
fire("BAG_UPDATE_DELAYED")

-- The menus: a mock of the client's that records what is on them.
local function menuNode(text, get, run)
    local node = { text = text, get = get, run = run, items = {} }
    local function add(_, label, a, b)
        local child = b and menuNode(label, a, b) or menuNode(label, nil, a)
        node.items[#node.items + 1] = child
        return child
    end
    node.CreateButton, node.CreateRadio, node.CreateCheckbox = add, add, add
    node.SetEnabled = function(self, enabled) self.enabled = enabled end
    node.CreateTitle, node.CreateDivider = add, function() end
    return node
end
local menu
env.MenuUtil = { CreateContextMenu = function(owner, generator)
    menu = menuNode("root")
    generator(owner, menu)
    menu.frame = env.CreateFrame("Frame")
    return menu.frame
end }
env.MenuResponse = { Refresh = 2 }
local function entry(node, text)
    for _, child in ipairs(node.items) do if child.text == text then return child end end
    error("no menu entry " .. text)
end
local function click(frame, mouse) frame.scripts.OnClick(frame, mouse or "LeftButton") runTimers() end

-- Moving groups, from a heading and from the View menu.
click(headingOf("Trade goods"))
assert(entry(menu, "Move up").run() == 2, "the menu stays open")
entry(menu, "Move up").run()
assert(labels() == "Equipment,Trade goods,Consumables,Quest,Junk,Empty", labels())
click(window().view)
assert(menu.frame.point[2] == window(), "beside the window, not over the grid")
assert(entry(menu, "Small groups side by side").enabled())
bags.db.group = "none"
assert(not entry(menu, "Small groups side by side").enabled())
bags.db.group = "kind"
do -- A wide font: the button grows instead of cutting its name.
    local real = client.methods.GetStringWidth
    client.methods.GetStringWidth = function() return 60 end
    bags:UpdateHeader()
    assert(window().view:GetWidth() >= 72, "View fits: " .. window().view:GetWidth())
    client.methods.GetStringWidth = real
    bags:UpdateHeader()
end
entry(menu, "Arrange groups").run()
local panel = bags.groupPanel
assert(panel:IsShown() and panel.point[2] == window(), "the Groups window, beside the bags")
local function rows()
    local list = {}
    for _, row in ipairs(panel.rows) do if row:IsShown() then list[#list + 1] = row.label.text end end
    return table.concat(list, ",")
end
assert(rows() == "Equipment,Trade goods,Food and drink,Consumables,Quest,Other,Junk", rows())
assert(not panel.rows[1].up:IsEnabled() and not panel.rows[7].down:IsEnabled() and not panel.rows[1].remove:IsShown())
panel.rows[7].scripts.OnDragStart(panel.rows[7])
panel.rows[2].mouseOver = true
panel.rows[7].scripts.OnDragStop(panel.rows[7])
panel.rows[2].mouseOver = nil
assert(rows():find("^Equipment,Junk,Trade goods"), "dragged: " .. rows())
assert(labels() == "Equipment,Junk,Trade goods,Consumables,Quest,Empty", labels())
panel.rows[1].down:Click()
assert(rows():find("^Junk,Equipment"), rows())
panel.rows[1].scripts.OnDragStart(panel.rows[1])
panel.rows[1].scripts.OnDragStop(panel.rows[1])
assert(rows():find("^Junk,Equipment"), "dropped nowhere: no change")
assert(bags:MoveGroup("nothing", 1) == false)
assert(#bags.db.groupOrder == #bags.GROUPS, "the whole order is kept")
click(headingOf("Empty"))
assert(entry(menu, "By name"), "Empty has no menu")

-- Your own groups: from the search, first in the list.
window().search:SetText("cl")
bags:SetSearch("cl")
click(window().view)
entry(menu, "New group: cl").run()
assert(panel.name:GetText() == "cl" and panel.query:GetText() == "cl", "ready to add")
panel.add:Click()
assert(panel.name:GetText() == "" and rows():find("^cl,"), rows())
assert(labels():find("^cl,"), labels())
ids = shownIDs()
assert(ids[1] == 700 and ids[2] == 400, "Fine Cloak and Linen Cloth")
state.output = {}
entry(menu, "New group: cl").run()
panel.add:Click()
assert(hasOutput("already is a group"), "no two of one name")
bags:SetSearch("")
click(headingOf("cl"))
assert(entry(menu, "Remove this group"))
panel.rows[1].remove:Click()
assert(not rows():find("cl,", 1, true), rows())
assert(not labels():find("cl,", 1, true) and #bags.db.groupOrder == #bags.GROUPS, labels())

-- An item dropped on a heading stays in that group.
state.cursor = 200
headingOf("Quest").scripts.OnReceiveDrag(headingOf("Quest"))
runTimers()
assert(bags.db.itemGroups[200] == "quest" and state.cursor == nil, "assigned; back in its slot")
assert(not labels():find("Consumables", 1, true), labels())
-- On Junk it is junk; in another group it no longer is.
state.cursor = 200
click(headingOf("Junk"))
assert(bags.db.markedJunk[200] and bags.db.itemGroups[200] == nil and bags:IsJunkItem(200), "junk")
state.cursor = 200
headingOf("Quest").scripts.OnReceiveDrag(headingOf("Quest"))
assert(not bags:IsJunkItem(200) and bags.db.itemGroups[200] == "quest", "not junk any more")
-- A poor item put in a group is protected from selling, until it goes back.
state.cursor = 300
click(window().view)
assert(not entry(menu, "Quest").get() and entry(menu, "Its own group").get())
entry(menu, "Quest").run()
assert(not bags:IsJunkItem(300) and entry(menu, "Quest").get())
entry(menu, "Its own group").run()
assert(bags:IsJunkItem(300) and bags.db.itemGroups[300] == nil)
-- An empty group made by name takes items from the View button.
command("group Raid")
command("group Potions = potion")
assert(#bags.db.ownGroups == 2 and bags.db.ownGroups[2].query == "potion")
state.cursor = 600
click(window().view)
entry(menu, "Raid").run()
assert(labels():find("Raid", 1, true), labels())
command("ungroup raid")
assert(bags.db.itemGroups[600] == nil and #bags.db.ownGroups == 1, "its items go back")
bags:ResetGroups()
assert(next(bags.db.itemGroups) == nil and #bags.db.ownGroups == 0 and #bags.db.groupOrder == 0)
assert(labels() == "Equipment,Consumables,Trade goods,Quest,Junk,Empty", labels())

-- Grouped by kind, AuroUI's own tabs go; saved searches stay.
assert(window().tabBar.hidden and #bags:Tabs() == 0, "no tabs that repeat the headings")
bags:AddTab("cloth")
bags:Rebuild()
assert(not window().tabBar.hidden and #bags:Tabs() == 2, "All and the saved search")
bags:RemoveTab(1)
bags:Rebuild()

-- By bag, with each bag's role (BAG-18): Blizzard's own per-bag flags.
local flags, backpack = {}, {}
env.C_Container.GetBagSlotFlag = function(id, value) return flags[id .. ":" .. value] == true end
env.C_Container.SetBagSlotFlag = function(id, value, on) flags[id .. ":" .. value] = on end
env.C_Container.GetBackpackAutosortDisabled = function() return backpack.sort == true end
env.C_Container.SetBackpackAutosortDisabled = function(on) backpack.sort = on end
env.C_Container.GetBackpackSellJunkDisabled = function() return backpack.sell == true end
env.C_Container.SetBackpackSellJunkDisabled = function(on) backpack.sell = on end
set("order", "bag")
set("group", "bag")
ids = shownIDs()
assert(ids[1] == 300 and ids[2] == 200 and ids[5] == 0 and ids[17] == 400, "each bag: items, then its empties")
local names = { bags.BagName(0), bags.BagName(1), bags.BagName(2) }
assert(labels() == table.concat(names, ","), labels())
click(headingOf(names[2]))
entry(menu, "Consumables").run()
assert(flags["1:4"] == true and entry(menu, "Consumables").get(), "Blizzard's flag")
assert(labels() == names[1] .. "," .. names[2] .. ": Consumables," .. names[3], labels())
entry(menu, "Consumables").run()
assert(flags["1:4"] == false and bags.RoleText(1) == nil)
-- The backpack and the herb bag take no role, but have the other two.
for _, id in ipairs({ 0, 2 }) do
    assert(not bags.CanHaveRole(id))
    bags:OpenBagMenu(window(), id)
    assert(not pcall(entry, menu, "Junk") and entry(menu, "Leave out when sorting"))
end
bags:OpenBagMenu(window(), 0)
entry(menu, "Leave out when sorting").run()
assert(backpack.sort == true and bags.SkipsSort(0))
entry(menu, "Leave out when sorting").run()
-- Junk in a bag that keeps it is not sold.
local junkCount = bags:CountJunk()
entry(menu, "Never sell junk from it").run()
assert(bags:CountJunk() < junkCount and bags.KeepsJunk(0), "the backpack's junk stays")
entry(menu, "Never sell junk from it").run()
assert(bags:CountJunk() == junkCount)
-- Right-click on the bag bar opens the same menu; an empty bag slot has none.
menu, state.bagCalls = nil, {}
click(window().bagBar.buttons[2].button, "RightButton")
assert(entry(menu, "Reagents"))
menu, state.bagCalls = nil, {}
click(window().bagBar.buttons[4].button, "RightButton")
assert(menu == nil and #state.bagCalls == 0, "nothing picked up")
-- An item dropped on a bag's heading goes into that bag, out of combat.
state.cursor = 200
click(headingOf(names[2]))
assert(#state.bagCalls == 1 and state.bagCalls[1]:find("^put:"), "into the bag")
state.combat = true
click(headingOf(names[2]))
assert(#state.bagCalls == 1, "not in combat")
state.combat = false
state.cursor, state.bagCalls = nil, {}
-- Collapsed empties: one per bag.
set("collapseEmpty", true)
assert(window().slotCount == 7 + 3, "one empty slot in each bag: " .. window().slotCount)
set("collapseEmpty", false)
-- The settings the View menu changes; a group turns the one-bag grid on.
panel:Hide()
set("compact", false)
assert(not window().groupBreaks, "no groups without the one-bag grid")
click(window().view)
entry(menu, "By kind").run()
assert(bags.db.compact and bags.db.group == "kind" and entry(menu, "By kind").get())
-- A development build's saved "In sections".
do
    local saved = copy(bags.db)
    saved.order, saved.itemGroups, saved.groupOrder = "sections", { [5] = "quest", x = "quest" }, { "junk", 4 }
    bags:Repair(saved)
    assert(saved.order == "type" and saved.group == "kind", "kept as groups")
    assert(saved.itemGroups[5] == "quest" and saved.itemGroups.x == nil and #saved.groupOrder == 1, "repaired")
end
set("group", "none")
assert(not window().groupBreaks and not window().headings[1]:IsShown(), "no headings without groups")
state.output, state.cleared, env.MenuUtil = {}, 0, nil
noWrites("groups")
set("order", "bag")
set("compact", false)
ids = shownIDs()
assert(ids[1] == 300 and ids[2] == 200 and ids[3] == 0 and ids[4] == 100, "bag order with gaps")
set("compact", true)
set("showKeyring", true)
assert(window().slotCount == 36, "the keyring (BAG-12)")
set("showKeyring", false)
set("perRow", 8)
local s = engine.Pixel:Px(36) + engine.Pixel:Px(2)
local _, _, _, x9, y9 = unpack(window().slots[9].point)
assert(x9 == 0 and y9 == -s, "slot 9 starts row 2 with eight per row")
set("perRow", 10)
noWrites("layouts")

-- Upgrade arrows (BAG-15) ------------------------------------------------------------------------

local function slotOf(itemID)
    for i = 1, window().slotCount do
        local info = part(i).info
        if info and info.itemID == itemID then return part(i) end
    end
end
bags:Rebuild()
assert(slotOf(700).upgrade:IsShown(), "a level 40 cloak over a level 30 one")
assert(slotOf(100).upgrade:IsShown(), "a level 55 sword over a level 50 sword")
assert(not slotOf(200).upgrade:IsShown() and not slotOf(500).upgrade:IsShown(), "only gear")
bags:SetSearch("upgrade")
assert(bags:MatchesSearch(slotOf(700).info) and not bags:MatchesSearch(slotOf(200).info), "search upgrade")
-- Junk is never an upgrade: marked by hand or poor, in the arrow and the search.
command("junk 700")
assert(slotOf(700).junk:IsShown() and not slotOf(700).upgrade:IsShown(), "marked junk loses the arrow")
assert(not bags:MatchesSearch(slotOf(700).info), "search upgrade skips junk")
command("junk 700")
assert(slotOf(700).upgrade:IsShown() and bags:MatchesSearch(slotOf(700).info), "unmarked, it is back")
local greyCloak = { itemID = 700, quality = 0, hyperlink = "|Hitem:700::|h[Fine Cloak]|h" }
assert(bags.UpgradeOver(greyCloak) == nil, "poor gear is junk")
bags.db.protectedJunk[700] = true
assert(bags.UpgradeOver(greyCloak) == 10, "poor gear you keep still counts")
bags.db.protectedJunk[700] = nil
bags:SetSearch("")
-- Wearing better: no arrow after the equipment changes.
state.worn[15] = "|Hitem:700::|h[Fine Cloak]|h"
fire("PLAYER_EQUIPMENT_CHANGED", 15)
runTimers()
assert(not slotOf(700).upgrade:IsShown(), "the same level is no upgrade")
-- A two-hander in hand: a one-handed sword is not compared with it.
state.worn[16] = "|Hitem:930::|h[Big Staff]|h"
fire("PLAYER_EQUIPMENT_CHANGED", 16)
runTimers()
assert(not slotOf(100).upgrade:IsShown(), "not against another kind of weapon")
assert(bags.UpgradeOver({ itemID = 940, quality = 2, hyperlink = "|Hitem:940::|h[Plate Helm]|h" }) == nil,
    "a mage can't wear plate")
env.UnitClass = function() return "Warrior", "WARRIOR" end
bags.ForgetWorn()
assert(bags.UpgradeOver({ itemID = 940, quality = 2, hyperlink = "|Hitem:940::|h[Plate Helm]|h" }) == 70,
    "a warrior at 60 can, over an empty head")
-- Armor order: cloth over worn leather is no upgrade, whatever its level.
local function legs(itemID) return { itemID = itemID, quality = 2, hyperlink = "|Hitem:" .. itemID .. "::|h[Legs]|h" } end
assert(bags.UpgradeOver(legs(950)) == 59, "cloth over bare legs")
state.worn[7] = "|Hitem:960::|h[Fine Leggings]|h"
bags.ForgetWorn()
assert(bags.UpgradeOver(legs(950)) == nil, "cloth over leather")
assert(bags.UpgradeOver(legs(970)) == 4, "leather over leather, no stats to read")
-- Stats: only losses is no upgrade; one gain leaves it to the item level.
state.stats[960] = { RESISTANCE0_NAME = 138, ITEM_MOD_AGILITY_SHORT = 16, ITEM_MOD_STAMINA_SHORT = 18 }
state.stats[970] = { RESISTANCE0_NAME = 138, ITEM_MOD_AGILITY_SHORT = 10 }
assert(bags.UpgradeOver(legs(970)) == nil, "only loses stats")
state.stats[970].ITEM_MOD_STRENGTH_SHORT = 5
assert(bags.UpgradeOver(legs(970)) == 4, "gains one stat")
state.stats[970] = { RESISTANCE0_NAME = 138, ITEM_MOD_AGILITY_SHORT = 16, ITEM_MOD_STAMINA_SHORT = 18 }
assert(bags.UpgradeOver(legs(970)) == 4, "the same stats at a higher level")
state.stats[960] = { ITEM_MOD_AGILITY_SHORT = 16 }
state.worn[7] = "|Hitem:950::|h[Twill Pants]|h"
bags.ForgetWorn()
ITEMS[960].level = 60
assert(bags.UpgradeOver(legs(960)) == 1, "heavier armor is fine")
state.worn[7], state.stats = nil, {}
bags.ForgetWorn()
env.UnitClass = function() return "Mage", "MAGE" end
set("upgradeMarks", false)
assert(not slotOf(100).upgrade:IsShown())
state.worn[15], state.worn[16] = "|Hitem:910::|h[Old Cloak]|h", "|Hitem:920::|h[Old Sword]|h"
fire("PLAYER_EQUIPMENT_CHANGED", 15)
runTimers()
assert(not slotOf(700).upgrade:IsShown(), "turned off")
set("upgradeMarks", true)
assert(slotOf(700).upgrade:IsShown())
noWrites("upgrades")

-- Finished quests (BAG-20) ------------------------------------------------------------------------

local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local function finishedMark() return slotOf(400).quest:IsShown() and slotOf(400).quest.texture == CHECK end
local function redraw() fire("QUEST_TURNED_IN", 77) end
local function finishedLines()
    local lines = {}
    local owner
    for button, known in pairs(bags.parts) do if known == slotOf(400) then owner = button end end
    state.itemTooltip({ GetOwner = function() return owner end,
        AddLine = function(_, text) lines[#lines + 1] = text end })
    return #lines
end
redraw()
assert(not slotOf(400).quest:IsShown() and finishedLines() == 0, "not a quest item")
state.starts[400] = 77
redraw()
assert(slotOf(400).quest:IsShown() and not finishedMark() and finishedLines() == 0, "a quest still to do")
state.questDone = true
redraw()
assert(finishedMark() and finishedLines() == 1, "handing the quest in marks the item")
assert(slotOf(500).quest.texture ~= CHECK, "other quest items keep their mark")
bags:SetSearch("finished")
assert(not slotOf(400).dim:IsShown() and slotOf(500).dim:IsShown(), "search finished")
bags:SetSearch("")
assert(not bags:IsJunk(slotOf(400).info), "finished is not junk")
for _, key in ipairs({ "onQuest", "repeatable" }) do
    state[key] = true
    redraw()
    assert(not finishedMark() and finishedLines() == 0, key .. " is not finished")
    state[key] = nil
end
-- Without an answer from the client there is no mark.
local isRepeatable = env.C_QuestLog.IsRepeatableQuest
env.C_QuestLog.IsRepeatableQuest = nil
redraw()
assert(not finishedMark(), "unknown is not finished")
env.C_QuestLog.IsRepeatableQuest = isRepeatable
set("questDoneMarks", false)
assert(slotOf(400).quest:IsShown() and not finishedMark() and finishedLines() == 0, "turned off")
set("questDoneMarks", true)
assert(finishedMark())
state.starts, state.questDone = {}, nil
redraw()

-- Questie's list, through a stand-in for QuestieDB's public API.
local questieQuests = {
    [81] = { sourceItemId = 500 },
    [82] = { objectives = { {}, {}, { { 500, nil, 0 }, { 400, nil, 0 } } } },
    [83] = { requiredSourceItems = { 500 }, requiredRaces = 77 },
    [84] = { sourceItemId = 500, requiredClasses = 1 },
}
env.UnitFactionGroup = function() return "Horde" end
env.UnitClass = function() return "Mage", "MAGE", 8 end
local questieOption
for _, entry in ipairs(engine.modules.AuroBags.options.settings) do
    if entry.key == "questieList" then questieOption = entry end
end
assert((questieOption.disabled()), "no Questie, no choice")
local reads = 0
env.GetLibQuestieDB = function(contract, name)
    assert(contract == 7 and name == "AuroBags")
    return { Enum = { factionRaceMasks = { Alliance = 77, Horde = 178 } }, Quest = {
        GetAllIds = function() return { 81, 82, 83, 84 } end,
        Get = function(id, key) reads = reads + 1; return questieQuests[id][key] end,
    } }
end
assert(not questieOption.disabled())
local function questLetter() redraw() return slotOf(500).quest.texture == CHECK end
local function tick()
    for _, t in ipairs(state.tickers) do if not t.cancelled then t.fn() end end
    runTimers()
end
state.done = { [81] = true }
state.collected = true -- The game names no quest for an item you collect.
state.tickers = {}
assert(not questLetter() and reads == 0, "nothing is read before its turn")
tick()
assert(reads > 0 and not questLetter(), "one quest is still open")
state.done[82] = true
assert(questLetter(), "the other faction's and another class's quest don't count")
assert(not slotOf(400).quest:IsShown(), "trade goods are never marked by Questie's list")
bags:SetSearch("finished")
assert(not slotOf(500).dim:IsShown() and slotOf(400).dim:IsShown(), "search finds it")
bags:SetSearch("")
questieQuests[82].specialFlags = 1
assert(questLetter(), "a quest's kind is read once")
set("questieList", false)
assert(not questLetter(), "Questie's list off")
set("questieList", true)
assert(questLetter())
set("questDoneMarks", false)
assert(not questLetter() and slotOf(500).quest:IsShown(), "all marks off")
set("questDoneMarks", true)
state.collected = nil
assert(not questLetter(), "a quest it starts that is still open wins over Questie's list")
state.done, env.GetLibQuestieDB = {}, nil
env.UnitClass = function() return "Mage", "MAGE" end
redraw()
noWrites("finished quests")

-- Other characters (BAG-16) ----------------------------------------------------------------------

state.output = {}
command("alts")
local others = env.AuroBagsAlts
assert(others and others:IsShown() and others.note.text:find("Turn on AuroAlts", 1, true), "needs AuroAlts")
local alts = {
    { key = "Alt-Realm", name = "Alt", class = "PRIEST", level = 20, seen = 1700000000, bankSeen = 1700000000,
      bags = { [400] = 40, [200] = 3, [100] = 1 }, bank = { [600] = 12 } },
    { key = "Bank-Realm", name = "Bank", class = "MAGE", level = 1, seen = 1700000000, bags = {}, bank = {} },
}
local opened
local function meta(itemID) return ITEMS[itemID].name, "icon" .. itemID, QUALITY[itemID] end
engine.Layout:Publish("AuroAlts", "altInventories", function() return alts, meta, function(...) opened = { ... } end end)
local function people()
    local list = {}
    for _, row in ipairs(others.people.items) do list[#list + 1] = row.name .. " " .. row.detail end
    return table.concat(list, ",")
end
assert(others.count == 4 and people() == "All characters 2,Alt 20,Bank 1", "starts on everyone, everywhere: " .. people())
alts[2].mail = { [400] = 5 }
bags:RefreshOthers()
for _, item in ipairs(bags.OtherItems()) do assert(item.itemID ~= 400 or item.count == 45, "added up over characters") end
others.search:SetText("linen")
others.search.scripts.OnTextChanged(others.search)
assert(others.count == 1 and people() == "All characters 45,Alt 40,Bank 5", "each one's matches: " .. people())
others.open:Click()
assert(opened[1] == "ALL" and opened[2] == "linen" and opened[3] == "all", "on to AuroAlts")
others.search:SetText("no such thing")
others.search.scripts.OnTextChanged(others.search)
assert(others.count == 0 and others.people.items[2].dim and others.note.text:find("Nothing matches", 1, true))
others.search:SetText("")
others.search.scripts.OnTextChanged(others.search)
alts[2].mail = nil
others.people.items[3].onClick()
assert(others.count == 0 and others.note.text:find("bank and mail not recorded yet", 1, true), others.note.text)
others.people.items[2].onClick()
bags.othersView.source = "bags"
bags:RefreshOthers()
assert(others.slots[1].fullAltCounts, "asks AuroAlts' tooltip for every character")
assert(others.count == 3 and others.note.text:find("3 kinds of item", 1, true), "read from AuroAlts")
local items = bags.OtherItems()
assert(items[1].itemID == 100 and items[2].itemID == 200 and items[3].itemID == 400 and items[3].count == 40,
    "by type")
assert(others.slots[3].countText.text == "40", "counts on the slots")
-- The bags' groups, order and slot size.
assert(not others.groupBreaks, "no groups while the bags have none")
set("group", "kind")
local function otherLabels()
    local list = {}
    for _, heading in ipairs(others.headings) do
        if heading:IsShown() then list[#list + 1] = heading.label.text end
    end
    return table.concat(list, ",")
end
assert(otherLabels() == "Equipment,Consumables,Trade goods", otherLabels())
bags:PlaceGroup("trade", 1)
assert(otherLabels() == "Trade goods,Equipment,Consumables", "follows the Groups window: " .. otherLabels())
bags:ResetGroups()
set("order", "name")
assert(bags.OtherItems()[1].itemID == 100 and bags.OtherItems()[2].itemID == 200)
set("order", "level")
assert(bags.OtherItems()[1].itemID == 100, "levels from the item ID")
set("order", "bag")
set("group", "bag")
assert(otherLabels() == "Equipment,Consumables,Trade goods", "no bags there: by kind")
set("group", "none")
assert(not others.groupBreaks and others.slots[1]:GetWidth() == window().slots[1]:GetWidth(), "the bags' slot size")
-- A long name widens the list, up to a limit.
alts[1].name = ("Immigration"):rep(4)
bags:RefreshOthers()
assert(others.people.frame:GetWidth() == 220 and others:GetWidth() > 220)
alts[1].name = "Alt"
bags:RefreshOthers()
others.search:SetText("linen")
others.search.scripts.OnTextChanged(others.search)
assert(others.count == 1, "search")
others.search:SetText("")
others.search.scripts.OnTextChanged(others.search)
bags.othersView.source = "bank"
bags:RefreshOthers()
assert(others.count == 1 and bags.OtherItems()[1].itemID == 600, "the bank")
bags.othersView.source = "bags"
command("alts bank")
assert(bags.othersView.key == "Bank-Realm" and others.count == 0, "by name")
bags.othersView.key = "Alt-Realm"
-- Rounding alone never shows the scroll bar.
others.area:SetHeight(100)
others.grid:SetHeight(100.4)
others.area:Update()
assert(not others.area.bar:IsShown(), "it fits")
others.grid:SetHeight(140)
others.area:Update()
assert(others.area.bar:IsShown(), "it scrolls")
engine.Layout:Publish("AuroAlts", "altInventories", nil)
assert(others.note.text:find("Turn on AuroAlts", 1, true), "AuroAlts turned off")
others:Hide()
noWrites("others")

-- Open state -------------------------------------------------------------------------------------

-- AuroBags' own close: the window stays closed until the next toggle.
window().close:Click()
assert(not shown() and state.open, "closed; Blizzard's bags stay as they were")
blizzard("ToggleAllBags")
assert(shown() and not state.open, "the next Blizzard toggle opens it")
blizzard("ToggleAllBags")
assert(not shown(), "and closes it")
-- The panel's readout.
engine.Layout:GetShared("bagToggle")()
assert(shown() and state.open and blizzardCalls == 3, "bagToggle opens the window without Blizzard")
command("toggle")
assert(not shown())
command("")
assert(shown(), "/auro bags toggles")
-- Escape hides it like any panel; the state follows.
window():Hide()
assert(not bags:WantShown(), "Escape closes it for good")
-- An explicit open-all realigns, a frame later: Blizzard's panels open the
-- bags from their own OnShow (the bank buys a new character's free tab right
-- after), so nothing of AuroBags may run inside the call.
env.OpenAllBags()
assert(not shown(), "nothing runs inside Blizzard's open-all")
runTimers()
assert(shown() and state.open, "the window follows on the next frame")
-- A close-all that closed nothing keeps the window.
state.opener = "MerchantFrame"
blizzard("CloseAllBags", "MailFrame")
assert(shown(), "another frame's close-all does nothing")
window().close:Click()
blizzard("CloseAllBags", "MailFrame")
assert(not shown() and state.open, "and keeps a closed window closed")
engine.Layout:GetShared("bagToggle")()
assert(shown())
blizzard("CloseAllBags", "MerchantFrame")
assert(not shown() and not state.open, "the opener's close-all closes it")
-- A bare close-all (the backpack toggle with separate bags) is followed, so
-- closing the window, then the toggle, is not a dead key press.
blizzard("OpenAllBags")
window().close:Click()
blizzard("CloseAllBags")
assert(shown() and not state.open, "followed like any toggle")
engine.Layout:GetShared("bagToggle")()
assert(not shown())
assert(blizzardCalls == 9, "AuroBags never calls Blizzard's bag functions: " .. blizzardCalls)
-- The window keeps no search, tab or focus once closed.
engine.Layout:GetShared("bagToggle")()
window().search:SetText("potion")
bags:SelectTab("junk")
engine.Layout:GetShared("bagToggle")()
assert(window().search:GetText() == "" and bags.activeTab == "all")
engine.Layout:GetShared("bagToggle")()
assert(window().slotCount == 32)
-- New items stop being new when the window closes.
state.newItems["0:2"] = true
fire("BAG_NEW_ITEMS_UPDATED")
assert(part(2).new.hidden == false, "new item glow")
engine.Layout:GetShared("bagToggle")()
assert(#state.removedNew > 0, "seen items are no longer new")
state.newItems = {}

-- Junk (BAG-07) -----------------------------------------------------------------------------------

-- A merchant opens the window and shows the junk button.
fire("MERCHANT_SHOW")
assert(shown() and bags.atMerchant)
assert(window().junk.hidden == false, "junk to sell")
assert(bags:CountJunk() == 1)
-- Dropping an item marks it.
state.cursor = 200
fire("CURSOR_CHANGED")
assert(window().junk.label.text == "Junk", "a drop target while dragging")
window().junk:Click()
assert(bags.db.markedJunk[200] and state.cleared == 1 and state.cursor == nil, "marked; the item goes back")
assert(bags:CountJunk() == 2)
-- Protecting a poor item.
command("protect 300")
assert(bags.db.protectedJunk[300] and bags:CountJunk() == 1, "protected")
command("protect 300")
assert(not bags.db.protectedJunk[300])
command("junk 200")
assert(not bags.db.markedJunk[200], "/auro bags junk toggles")
command("junk |cff|Hitem:200::|h[Healing Potion]|h|r")
assert(bags.db.markedJunk[200], "an item link works too")
command("junk 200")
command("protect abc")
assert(hasOutput("valid item ID"))
-- A quest item with unreadable quest state is kept (fail closed).
state.bags[0].slots[6] = item(800)
state.questError["0:6"] = true
fire("BAG_UPDATE_DELAYED")
local count, unknown = bags:CountJunk()
assert(count == 1 and unknown, "the unreadable one is kept")
-- Selling: one item per step, counted once it leaves its slot.
window().junk:Click()
runTimers()
assert(#state.used == 1 and state.used[1] == "0:1", "only the poor item is sold")
assert(hasOutput("sold 1 junk item"), "reports the sale")
assert(hasOutput("quest state could not be read"), "says why some were kept")
assert(state.bags[0].slots[6] ~= nil, "kept")
state.questError = {}
state.bags[0].slots[6] = nil
-- A sale the merchant refuses is not counted.
state.bags[0].slots[1] = item(300)
state.refuseSale, state.output = true, {}
bags:SellJunk()
runTimers()
assert(hasOutput("no junk was sold") and not hasOutput("sold 1"), "only sales that happened count")
state.refuseSale = nil
-- Not in combat.
state.combat = true
assert(bags:SellJunk() == 0 and hasOutput("after combat"))
state.combat = false
-- Automatic selling.
fire("MERCHANT_CLOSED")
assert(not bags.atMerchant and window().junk.hidden, "no junk button away from merchants")
set("autoSellJunk", true)
fire("MERCHANT_SHOW")
assert(#state.used == 3 and state.used[3] == "0:1", "auto sell")
fire("MERCHANT_CLOSED")
set("autoSellJunk", false)
assert(bags:SellJunk() == 0 and hasOutput("open a merchant"))
-- The merchant closed while AuroBags was off: no stale merchant flag.
fire("MERCHANT_SHOW")
assert(engine:SetModuleEnabled("AuroBags", false))
runTimers()
assert(engine:SetModuleEnabled("AuroBags", true))
runTimers()
assert(not bags.atMerchant and bags:SellJunk() == 0, "no selling without a merchant")
-- Blizzard's merchant window closed without the event: no selling either.
fire("MERCHANT_SHOW")
env.MerchantFrame = client.widget("Frame", "MerchantFrame", UIParent)
env.MerchantFrame:Hide()
assert(bags:SellJunk() == 0, "the merchant window must be open")
env.MerchantFrame = nil
fire("MERCHANT_CLOSED")
if shown() then engine.Layout:GetShared("bagToggle")() end
engine.Layout:GetShared("bagToggle")()

-- Sorting (BAG-08) --------------------------------------------------------------------------------

command("sort")
assert(state.sorted == 1 and state.rightToLeft == false)
set("reverseSort", true)
window().sort:Click()
assert(state.sorted == 2 and state.rightToLeft == true)
state.combat = true
command("sort")
assert(state.sorted == 2 and hasOutput("sorted after combat"))
state.combat = false

-- Combat ------------------------------------------------------------------------------------------

local buttons = #itemButtons()
state.combat = true
state.bags[0].slots[3] = item(400, 3)
fire("BAG_UPDATE_DELAYED")
assert(#itemButtons() == buttons, "no buttons are made in combat")
assert(bags.rebuildPending, "the rebuild waits")
local inPlace
for i = 1, window().slotCount do
    if part(i).bag == 0 and part(i).slot == 3 then inPlace = part(i) end
end
assert(inPlace and inPlace.info and inPlace.info.itemID == 400, "the slot is redrawn where it is")
-- Moving waits too.
window().scripts.OnDragStart(window())
assert(not window().moving and hasOutput("moved after combat"))
state.combat = false
fire("PLAYER_REGEN_ENABLED")
assert(not bags.rebuildPending and shownIDs()[1] == 200 and shownIDs()[2] == 400, "rebuilt after combat")

-- Moving ------------------------------------------------------------------------------------------

window().centerX, window().centerY = 900, 200
window().scripts.OnDragStart(window())
assert(window().moving)
window().scripts.OnDragStop(window())
local position = bags.db.position
assert(position.point == "TOPRIGHT" and position.x ~= -98, "the spot is saved, held by the top edge")
local point, relative, relPoint = unpack(window().points[1])
assert(point == "TOPRIGHT" and relative == UIParent and relPoint == "BOTTOMRIGHT")
command("reset")
assert(bags.db.position.x == -98 and bags.db.position.y == 330, "reset")
-- Blizzard Classic and Modern: above Blizzard's bag bar, left of bars 4 and 5; reset keeps the layout.
assert(engine.Layout:ApplyLayout("classic"))
assert(bags.db.position.x == -105 and bags.db.position.y == 132 and window().points[1][5] == 132)
assert(engine.Layout:ApplyLayout("modern"))
bags.db.position.x = 0
command("reset")
assert(bags.db.position.x == -105 and bags.db.position.y == 347, "reset to the active layout's spot")
assert(engine.Layout:ApplyLayout("aurochs") and bags.db.position.x == -98 and bags.db.position.y == 330)
-- A new height moves the bottom edge: the top stays where it is.
do
    if not shown() then bags:Toggle() end
    local function top()
        local place = bags.db.position
        local _, y = engine.Layout:CentreOf(place, window():GetWidth(), window():GetHeight())
        return y + window():GetHeight() / 2, y - window():GetHeight() / 2
    end
    local perRow = bags.db.perRow
    local height, above, below = window():GetHeight(), top()
    set("perRow", 6)
    local newAbove, newBelow = top()
    assert(window():GetHeight() > height and math.abs(newAbove - above) < 0.01 and newBelow < below, "grows down")
    assert(bags.db.position.point == "TOPRIGHT" and bags.db.position.relPoint == "BOTTOMRIGHT")
    assert(window().points[1][1] == "TOPRIGHT", "and the window is held there")
    set("perRow", perRow)
    assert(math.abs(top() - above) < 0.01 and window():GetHeight() == height, "and shrinks back up")
    -- A spot saved without an anchor (from the centre) is held by its top too.
    local place = bags.db.position
    place.point, place.relPoint, place.x, place.y = nil, nil, 10, 20
    above = top()
    set("perRow", 6)
    assert(place.point == "TOP" and math.abs(top() - above) < 0.01, "from the centre")
    set("perRow", perRow)
    command("reset")
    assert(place ~= bags.db.position and bags.db.position.point == "BOTTOMRIGHT", "reset")
end
noWrites("actions")

-- Repair ------------------------------------------------------------------------------------------

local damaged = { slotSize = 400, spacing = -1, perRow = 2.5, fontSize = "big", order = "random", compact = "yes",
    markedJunk = { [5] = true, bad = true, [6] = "yes" }, protectedJunk = 7,
    customTabs = { { label = "Cloth", query = "cloth" }, { label = "" }, "x" }, position = { x = "left" } }
for key, value in pairs(bags.defaults) do if damaged[key] == nil then damaged[key] = value end end
local fixed = bags:Repair(damaged)
assert(damaged.slotSize == 36 and damaged.spacing == 2 and damaged.perRow == 10 and damaged.fontSize == 11)
assert(damaged.order == "bag" and damaged.compact == true)
assert(damaged.markedJunk[5] and damaged.markedJunk.bad == nil and damaged.markedJunk[6] == nil)
assert(type(damaged.protectedJunk) == "table")
assert(#damaged.customTabs == 1 and damaged.customTabs[1].query == "cloth")
assert(damaged.position.point == "BOTTOMRIGHT", "position restored")
assert(#fixed >= 10, "every fix is reported")

-- The bank view (BAG-09), moving shown items (BAG-10) and restock (BAG-11) -------------------------
-- Character bank tabs 6 and 7, the warband bank's tab 15; Blizzard's bank shows one type.

state.bags[6] = { size = 8, family = 0, slots = { [1] = item(400, 20), [2] = item(200, 3) } }
state.bags[7] = { size = 8, family = 0, slots = { [1] = item(600, 5) } }
state.bags[15] = { size = 8, family = 0, slots = { [1] = item(700) } }
local bankType = 0
local bankFrame = guard(client.widget("Frame", "BankFrame", UIParent), "BankFrame")
env.BankFrame = bankFrame
rawset(bankFrame, "GetActiveBankType", function() return bankType end)
env.C_Bank = {
    CanViewBank = function() return true end,
    FetchPurchasedBankTabIDs = function(kind) return kind == 0 and { 6, 7 } or { 15 } end,
    IsItemAllowedInBankType = function() return true end,
}
env.ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { b, s } end }
local function bankView() return env.AuroBagsBankFrame end
local function bankShown() return bankView() ~= nil and bankView():IsShown() end

assert(bags.db.bankView == false and bags.db.restock == false, "off by default")
fire("BANKFRAME_OPENED")
assert(not bankShown(), "off: Blizzard's bank alone, as before")
set("bankView", true)
assert(bankShown() and bankView().title:GetText() == "Bank", "the view beside Blizzard's bank")
assert(bankView().points[1][2] == bankFrame, "anchored to Blizzard's bank, which is only read")
assert(bankView().slotCount == 16 and bankView().free:GetText() == "13/16 free", "every purchased tab")
do -- The bank's empty slots carry the same bull as the bags'.
    local was = engine.Appearance:Get(nil, "theme")
    assert(engine.Appearance:Set(nil, "theme", "aurochs"))
    for i = 1, bankView().slotCount do
        local slot = bags.parts[bankView().slots[i]]
        assert(slot.slotArt.hidden == (slot.info ~= nil), "a bull behind empty bank slots only")
    end
    assert(engine.Appearance:Set(nil, "theme", was))
end
bankType = 2
bankView().scripts.OnUpdate(bankView(), 1)
assert(bankView().title:GetText() == "Warband bank" and bankView().slotCount == 8, "follows the bank shown")
bankType = 0
bankView().scripts.OnUpdate(bankView(), 1)
assert(bankView().slotCount == 16)
-- Grouped like the bags: by kind, or by bank tab.
set("group", "kind")
assert(bankView().headings[1]:IsShown() and window().headings[1]:IsShown(), "headings in the bank view")
set("group", "bag")
assert(bankView().headings[1].label.text == "Tab 1", bankView().headings[1].label.text)
bankView().headings[1].scripts.OnClick(bankView().headings[1], "LeftButton")
set("group", "none")
assert(not bankView().headings[1]:IsShown())

-- Deposit and Take move only what the search or tab shows, one item a step, never in combat.
state.output, state.used = {}, {}
command("deposit")
assert(hasOutput("search or pick a tab first") and #state.used == 0, "nothing chosen, nothing moves")
bags:SetSearch("linen")
command("deposit")
for _, used in ipairs(state.used) do
    local id, slot = used:match("^(%-?%d+):(%d+)@0$")
    assert(id and env.C_Container.GetContainerItemInfo(tonumber(id), tonumber(slot)) == nil, "into this bank: " .. used)
end
assert(#state.used == 2 and hasOutput("moved 2 items to the bank"), "both Linen Cloth stacks the search shows")
state.combat = true
command("withdraw")
assert(hasOutput("items can be moved after combat"))
state.combat = false
bags:SetSearch("peace")
state.used = {}
command("withdraw")
assert(#state.used == 1 and state.used[1] == "7:1" and hasOutput("took 1 item from the bank"), "from the bank only")
bags:SetSearch("")

-- Restock: per character, whole stacks smallest first.
command("restock 200 8")
assert(bags.store.char.restock[200] == 8 and hasOutput("restock Healing Potion to 8"))
command("restock list")
assert(hasOutput("Healing Potion (200) x8"))
state.used = {}
command("restock")
assert(state.used[1] == "6:2" and hasOutput("restocked from 1 bank stack"), "the 3 potions make up the 8")
command("restock 200 0")
assert(bags.store.char.restock[200] == nil)
command("restock 300 2")
command("restock clear")
assert(bags:RestockCount() == 0 and hasOutput("the restock list is cleared"))

-- Closing the bank or turning the view off hides it; Blizzard's bank is never touched.
fire("BANKFRAME_CLOSED")
assert(not bankShown())
command("deposit")
assert(hasOutput("open the bank to move items"))
fire("BANKFRAME_OPENED")
assert(bankShown())
set("bankView", false)
assert(not bankShown())
fire("BANKFRAME_CLOSED")
for _, id in ipairs({ 6, 7, 15 }) do state.bags[id] = nil end
noWrites("bank")
assert(#state.errors == 0, state.errors[1])

-- Off ---------------------------------------------------------------------------------------------

assert(engine:SetModuleEnabled("AuroBags", false))
runTimers()
assert(not bags.active and not shown(), "the window goes away")
for _, frame in ipairs(blizzardBags) do assert(frame.parent == UIParent, frame.name .. " given back") end
assert(engine.Layout:GetShared("bagToggle") == nil, "bagToggle withdrawn")
local calls = blizzardCalls
blizzard("ToggleAllBags")
assert(not shown() and blizzardCalls == calls + 1, "Blizzard's bags are Blizzard's again")
command("sort")
assert(hasOutput("turn AuroBags on first"))
noWrites("off")
assert(#state.errors == 0, state.errors[1])
print("AuroBags: window, open state, search, tabs, layouts, groups, bag roles, upgrades, other characters, junk, sorting,"
    .. " combat, the bank view, moving, restock and repair passed")

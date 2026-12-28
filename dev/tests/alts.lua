-- M15: AuroAlts. Records over mock client APIs: login collection, bags and
-- bank (failed and empty reads keep the last record), worn gear, mail and
-- mail sent to an alt (SendMail hook), currencies (partial and empty lists),
-- professions (scan failure, empty list while loading, linked windows),
-- recipe items and who can learn them, lockouts, gold history, logout;
-- item tooltips through the data processor (counts, compact and Shift,
-- crafters with materials, learners, faction filter); the window (tabs,
-- search, sorting, selection, hide and forget, remembered place); the
-- launcher and minimap button; commands; repair that sets damaged records
-- aside; profiles; and turning it off.
-- Usage: lua dev/tests/alts.lua
local unpack = table.unpack or unpack
local client = dofile("dev/tests/support/client.lua")

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
local secret = setmetatable({}, { __tostring = function() return "secret" end })
local state = {
    combat = false, errors = {}, output = {}, timers = {}, now = 1000 * 86400, tooltip = {}, locked = {},
    shift = false, money = 1234567, raidInfo = 0, loads = {},
}
env.print = function(message) state.output[#state.output + 1] = tostring(message) end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return state.now end
env.time = function() return state.now end
local function timer(fn, delay)
    local t = { fn = fn, delay = delay }
    function t:Cancel() self.cancelled = true end
    state.timers[#state.timers + 1] = t
    return t
end
env.C_Timer = {
    After = function(delay, fn) timer(fn, delay) end,
    NewTimer = function(delay, fn) return timer(fn, delay) end,
    NewTicker = function(delay, fn) local t = timer(fn, delay); t.ticker = true; return t end,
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

-- The player -------------------------------------------------------------------------------------

local KEY = "Test Character-Test Realm"
env.GetUnitName = function() return "Test Character" end
env.UnitName = function() return "Test Character" end
env.GetRealmName = function() return "Test Realm" end
env.UnitClass = function() return "Mage", "MAGE" end
env.UnitLevel = function() return 60 end
env.UnitFactionGroup = function() return state.faction or "Alliance" end
env.GetMoney = function() return state.money end
env.UnitXP = function() return 500 end
env.UnitXPMax = function() return 1000 end
env.GetXPExhaustion = function() return 300 end
env.IsResting = function() return true end
env.GetMaxPlayerLevel = function() return 70 end
env.GetRealZoneText = function() return "Stormwind City" end
env.GetSubZoneText = function() return "Trade District" end
env.GetBindLocation = function() return "Goldshire" end
env.RequestRaidInfo = function() state.raidInfo = state.raidInfo + 1 end
env.IsShiftKeyDown = function() return state.shift end
env.IsControlKeyDown = function() return false end
env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 },
    PRIEST = { r = 1, g = 1, b = 1 }, ROGUE = { r = 1, g = 0.96, b = 0.41 } }
env.C_AddOns = { IsAddOnLoaded = function() return false end }
env.ITEM_MIN_SKILL = "Requires %s (%d)"
env.ITEM_SPELL_KNOWN = "Already known"
env.NUM_BAG_SLOTS = 4
env.NUM_REAGENTBAG_SLOTS = 0
env.Enum = { BagIndex = { CharacterBankTab_1 = 6 }, TooltipDataType = { Item = 0 } }

-- Items: 2589 Linen Cloth, 2592 Wool Cloth, 6948 Hearthstone, 2996 Bolt of Linen Cloth (crafted from 2
-- Linen Cloth), 2771 Tin Ore, 4345 Pattern: Brown Linen Robe (a tailoring recipe, skill 30) and 16000
-- Formula: Unknown (an item the client has not loaded).
local items = {
    [2589] = { name = "Linen Cloth", quality = 1, class = 7, subclass = 5 },
    [2592] = { name = "Wool Cloth", quality = 1, class = 7, subclass = 5 },
    [6948] = { name = "Hearthstone", quality = 1, class = 15, subclass = 0 },
    [2996] = { name = "Bolt of Linen Cloth", quality = 1, class = 7, subclass = 5 },
    [2771] = { name = "Tin Ore", quality = 1, class = 7, subclass = 7 },
    [4345] = { name = "Pattern: Brown Linen Robe", quality = 2, class = 9, subclass = 2,
        lines = { "Pattern: Brown Linen Robe", "Requires Tailoring (30)" } },
    [16000] = { name = "Formula: Unknown", quality = 1, class = 9, subclass = 8, loading = true },
}
env.C_Item = {
    GetItemInfo = function(id)
        local item = items[id]
        if not item or item.loading then return nil end
        return item.name, "|Hitem:" .. id .. "|h[" .. item.name .. "]|h", item.quality, 1, 1, "", "", 20, "", 134400,
            0, item.class, item.subclass
    end,
    GetItemInfoInstant = function(id)
        local item = items[id]
        if not item then return nil end
        return id, "", "", "", 1000 + id, item.class, item.subclass
    end,
    GetItemNameByID = function(id) local item = items[id]; return item and not item.loading and item.name or nil end,
    RequestLoadItemDataByID = function(id) state.loads[#state.loads + 1] = id end,
    GetItemSubClassInfo = function(class, subclass) if class == 9 and subclass == 2 then return "Tailoring" end end,
}
env.C_TooltipInfo = { GetItemByID = function(id)
    local item = items[id]
    if not item or not item.lines then return nil end
    local lines = {}
    for i, text in ipairs(item.lines) do lines[i] = { leftText = text } end
    return { lines = lines }
end }

-- Containers: bags[bag] = { size, { slot = { itemID, count } } }.
state.bags = {
    [0] = { 16, { [1] = { 2589, 20 }, [2] = { 6948, 1 }, [3] = { 4345, 1 } } },
    [1] = { 10, { [1] = { 2589, 5 } } }, [2] = { 6, {} }, [3] = { 0, {} }, [4] = { 0, {} },
    [6] = { 28, { [1] = { 2592, 40 } } }, [7] = { 0, {} }, [8] = { 0, {} }, [9] = { 0, {} }, [10] = { 0, {} },
    [11] = { 0, {} },
}
env.C_Container = {
    GetContainerNumSlots = function(bag)
        if state.failSize == bag then error("no size") end
        local entry = state.bags[bag]
        return entry and entry[1] or 0
    end,
    GetContainerItemInfo = function(bag, slot)
        if state.failBag == bag then return secret end
        local entry = state.bags[bag] and state.bags[bag][2][slot]
        if not entry then return nil end
        return { itemID = entry[1], stackCount = entry[2], quality = 1 }
    end,
}
env.GetInventoryItemID = function(_, slot) if slot == 16 then return 2771 end end
env.GetInventoryItemQuality = function() return 2 end

-- Currencies: list entries; a header may be collapsed.
state.currencies = {
    { isHeader = true, name = "Misc", isHeaderExpanded = true },
    { name = "Honor", quantity = 500, currencyTypesID = 1901, iconFileID = 1 },
    { name = "Badge", quantity = 3, currencyTypesID = 42, iconFileID = 2 },
}
env.C_CurrencyInfo = {
    GetCurrencyListSize = function() return #state.currencies end,
    GetCurrencyListInfo = function(i) return state.currencies[i] end,
    GetCoinTextureString = function(copper) return math.floor(copper / 10000) .. "g" end,
}

-- Professions: Tailoring 75/150 and Mining 40/75.
state.professions = { { "Tailoring", 136249, 75, 150, 0, 0, 197 }, { "Mining", 136248, 40, 75, 0, 0, 186 } }
env.GetProfessions = function()
    local list = {}
    for i in ipairs(state.professions) do list[i] = i end
    return list[1], list[2], list[3], list[4], list[5]
end
env.GetProfessionInfo = function(i) return unpack(state.professions[i]) end
state.recipes = {
    [2963] = { name = "Bolt of Linen Cloth", item = 2996, reagents = { { 2589, 2 } } },
    [3914] = { name = "Brown Linen Pants", item = 4343, reagents = { { 2996, 2 } } },
}
state.open = { professionName = "Tailoring", skillLevel = 75, maxSkillLevel = 150 }
env.C_TradeSkillUI = {
    GetChildProfessionInfo = function() return state.open end,
    GetBaseProfessionInfo = function() return state.open end,
    GetAllRecipeIDs = function()
        if state.scanFails then return secret end
        local ids = {}
        for id in pairs(state.recipes) do ids[#ids + 1] = id end
        table.sort(ids)
        return ids
    end,
    GetRecipeInfo = function(id)
        local recipe = state.recipes[id]
        return recipe and { name = recipe.name, learned = true, icon = 5 }
    end,
    GetRecipeOutputItemData = function(id) return { itemID = state.recipes[id].item } end,
    GetRecipeCooldown = function(id) return state.recipes[id].cooldown end,
    GetRecipeSchematic = function(id)
        local slots = {}
        for i, reagent in ipairs(state.recipes[id].reagents) do
            slots[i] = { reagentType = 1, quantityRequired = reagent[2], reagents = { { itemID = reagent[1] } } }
        end
        return { reagentSlotSchematics = slots }
    end,
    IsTradeSkillLinked = function() return state.linked == true end,
}

-- Mail: an inbox of headers and attachments.
state.inbox = {}
env.GetInboxNumItems = function() return #state.inbox end
env.GetInboxHeaderInfo = function(i)
    local mail = state.inbox[i]
    return nil, nil, "Sender", "Subject", mail.money or 0, 0, mail.days or 30, mail.items and #mail.items or nil
end
env.GetInboxItem = function(i, j)
    local item = (state.inbox[i].items or {})[j]
    if not item then return nil end
    return items[item[1]].name, item[1], nil, item[2], 1
end
env.ATTACHMENTS_MAX_RECEIVE = 4
env.ATTACHMENTS_MAX_SEND = 4
state.sendItems, state.sendMoney = {}, 0
env.GetSendMailItem = function(i)
    local item = state.sendItems[i]
    if not item then return nil end
    return items[item[1]].name, item[1], 1, item[2], 1
end
env.GetSendMailMoney = function() return state.sendMoney end
state.sent = {}
env.SendMail = function(recipient) state.sent[#state.sent + 1] = recipient end
env.hooksecurefunc = function(object, method, hook)
    if type(object) == "string" then object, method, hook = env, object, method end
    local original = object[method]
    rawset(object, method, function(...)
        local result = { original(...) }
        hook(...)
        return unpack(result)
    end)
end

-- Lockouts.
state.saved = { { "Molten Core", 0, 3600 * 30, 0, true, false, 0, true, 40, "40 Player", 10, 4 } }
env.GetNumSavedInstances = function() return #state.saved end
env.GetSavedInstanceInfo = function(i) return unpack(state.saved[i]) end

-- The tooltip data processor.
state.postCalls = {}
env.TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn)
    state.postCalls[#state.postCalls + 1] = { kind = kind, fn = fn }
end }

local created = client.install(env)
env.Minimap = client.widget("Frame", "Minimap", env.UIParent)
local tip = env.GameTooltip
function tip:SetOwner(owner) self.owner = owner; state.tooltip = {} end
function tip:GetOwner() return self.owner end
function tip:SetText(text) state.tooltip[#state.tooltip + 1] = tostring(text) end
function tip:AddLine(text) state.tooltip[#state.tooltip + 1] = tostring(text) end
function tip:AddDoubleLine(left, right) state.tooltip[#state.tooltip + 1] = tostring(left) .. " = " .. tostring(right) end
function tip:SetItemByID(id) state.tooltip[#state.tooltip + 1] = "item:" .. id end
function tip:RefreshData() state.refreshed = (state.refreshed or 0) + 1 end
function tip:GetItem() return "Linen Cloth", "|Hitem:2589|h" end
local otherTip = client.widget("GameTooltip", "ShoppingTooltip1")
function otherTip:AddLine(text) state.tooltip[#state.tooltip + 1] = tostring(text) end
function otherTip:AddDoubleLine(left) state.tooltip[#state.tooltip + 1] = tostring(left) end

local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
-- LibDBIcon, recording: the buttons it would put on the minimap.
local icon = { objects = {} }
function icon:Register(name, object, db)
    local button = client.widget("Button", nil, env.Minimap)
    button.db, button.object = db, object
    button:SetShown(not db.hide)
    self.objects[name] = button
end
function icon:IsRegistered(name) return self.objects[name] ~= nil end
function icon:GetMinimapButton(name) return self.objects[name] end
function icon:Show(name) self.objects[name]:Show() end
function icon:Hide(name) self.objects[name]:Hide() end
env.LibStub = setmetatable({}, { __call = function(_, name, silent)
    if name == "LibDBIcon-1.0" then return icon end
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function(value) return value == secret end,
        CanAccessTable = function(t) return t ~= secret and not state.locked[t] end } }
end, __index = realLibStub })

-- AuroEngine and AuroAlts ------------------------------------------------------------------------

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
local engine, alts = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
env.AuroEngine = env.AuroEngine or engine
for _, file in ipairs({ "Data", "Cooldowns", "Window", "Tooltip", "Share", "Core" }) do
    load("AuroAlts/" .. file .. ".lua", "AuroAlts", alts)
end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
runTimers()
local function fire(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end
local function hasOutput(fragment)
    for _, line in ipairs(state.output) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end
local function command(text) env.SlashCmdList.AUROENGINE("alts " .. text) runTimers() end
local function hasTip(fragment)
    for _, line in ipairs(state.tooltip) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end
local function showItem(itemID, tooltip)
    tooltip = tooltip or tip
    tooltip:SetOwner(env.UIParent)
    state.tooltip = {}
    for _, call in ipairs(state.postCalls) do call.fn(tooltip, { id = itemID }) end
end
local Data, Window = alts.Data, alts.Window
local ldb = env.LibStub("LibDataBroker-1.1")

-- Off by default ---------------------------------------------------------------------------------

assert(engine.modules.AuroAlts and engine.modules.AuroAlts.status == "ready", "AuroAlts registered")
assert(not engine:IsModuleEnabled("AuroAlts"), "off by default")
assert(alts.data and alts.data.chars and next(alts.data.chars) == nil, "no records yet")
assert(#state.postCalls == 1 and state.postCalls[1].kind == 0, "one item post-call, registered at setup")
assert(alts.mailHooked, "SendMail hooked once")
local selfTest = dofile("dev/tests/support/selftest.lua")
assert(selfTest(engine, "AuroAlts") == "pass Sent mail is recorded.\nwarn This character is not recorded yet.",
    "the module check")
showItem(2589)
assert(#state.tooltip == 0, "no tooltip lines while off")
fire("PLAYER_MONEY")
assert(next(alts.data.chars) == nil, "nothing recorded while off")
assert(not icon:IsRegistered("AuroAlts") or not icon:GetMinimapButton("AuroAlts"):IsShown(), "no minimap button while off")
command("")
assert(hasOutput("turn AuroAlts on first"), "the window needs the module on")

-- Turning it on records the character ------------------------------------------------------------

command("enable")
local char = alts.data.chars[KEY]
assert(char, "turning it on records the current character")
assert(char.class == "MAGE" and char.level == 60 and char.faction == "Alliance" and char.gold == 1234567,
    "identity and gold")
assert(char.bags[2589] == 25 and char.bags[6948] == 1 and char.bagSlots.used == 4 and char.bagSlots.total == 32,
    "bags and free slots")
assert(char.equipped[2771] == 1, "worn gear")
assert(char.currencies[1901].quantity == 500 and char.currencies[42].quantity == 3, "currencies")
assert(char.professions.Tailoring.skill == 75 and char.professions.Mining.max == 75, "profession skills")
assert(char.zone == "Stormwind City" and char.bind == "Goldshire" and char.xpMax == 1000, "place and experience")
assert(char.goldHistory[1000] == 1234567, "today's gold reading")
assert(state.raidInfo == 1, "asks for lockouts")
assert(alts.data.items[2589][1] == "Linen Cloth", "item names cached once for the account")
assert(ldb:GetDataObjectByName("AuroAlts"), "a broker launcher")
assert(icon:IsRegistered("AuroAlts") and icon:GetMinimapButton("AuroAlts"):IsShown(), "a minimap button while on")
assert(alts.data.minimap.minimapPos == 220, "the button's place is account-wide")

-- Bags and the bank ------------------------------------------------------------------------------

state.bags[0][2][4] = { 2592, 3 }
state.failBag = 1
fire("BAG_UPDATE_DELAYED")
assert(char.bags[2592] == nil and char.bags[2589] == 25, "a bag that cannot be read keeps the last record")
assert(hasOutput("could not read your bags"), "and says so")
local warnings = #state.output
fire("BAG_UPDATE_DELAYED")
assert(#state.output == warnings, "once")
state.failBag = nil
fire("BAG_UPDATE_DELAYED")
assert(char.bags[2592] == 3 and char.bagSlots.used == 5, "read again when it can be")

fire("BANKFRAME_OPENED")
assert(char.bank[2592] == 40 and char.bankSeen == state.now, "the bank is recorded when opened")
state.bags[6] = { 0, {} }
fire("PLAYERBANKSLOTS_CHANGED")
assert(char.bank[2592] == 40, "an empty bank read keeps the record")
state.bags[6] = { 28, { [1] = { 2592, 30 } } }
state.failSize = 7
fire("PLAYERBANKSLOTS_CHANGED")
assert(char.bank[2592] == 40, "a failed bank container keeps the record")
state.failSize = nil
fire("PLAYERBANKSLOTS_CHANGED")
assert(char.bank[2592] == 30, "updated while open")
-- All nine of Forever's character tabs (6 to 14), not the account's after them.
state.bags[14], state.bags[15] = { 28, { [1] = { 2771, 7 } } }, { 28, { [1] = { 2996, 5 } } }
fire("PLAYERBANKSLOTS_CHANGED")
assert(char.bank[2771] == 7 and char.bank[2996] == nil, "the last character tab counts, the account's bank does not")
state.bags[14], state.bags[15] = nil, nil
fire("PLAYERBANKSLOTS_CHANGED")
fire("BANKFRAME_CLOSED")
state.bags[6] = { 28, {} }
fire("PLAYERBANKSLOTS_CHANGED")
assert(char.bank[2592] == 30, "not read once closed")

-- Currencies -------------------------------------------------------------------------------------

local saved = state.currencies
state.currencies = {}
fire("CURRENCY_DISPLAY_UPDATE")
assert(char.currencies[1901].quantity == 500, "an empty list changes nothing")
state.currencies = { { isHeader = true, name = "Misc", isHeaderExpanded = false } }
fire("CURRENCY_DISPLAY_UPDATE")
assert(char.currencies[1901].quantity == 500 and char.currencies[42].quantity == 3, "a collapsed header keeps amounts")
state.currencies = { saved[1], { name = "Honor", quantity = 0, currencyTypesID = 1901 }, saved[3] }
fire("CURRENCY_DISPLAY_UPDATE")
assert(char.currencies[1901] == nil and char.currencies[42].quantity == 3, "a currency read at zero is removed")
local hidden = setmetatable({}, {})
state.locked[hidden] = true
state.currencies = { saved[1], saved[2], hidden }
fire("CURRENCY_DISPLAY_UPDATE")
assert(char.currencies[1901].quantity == 500 and char.currencies[42].quantity == 3,
    "an unreadable entry keeps its last amount")

-- Professions ------------------------------------------------------------------------------------

fire("TRADE_SKILL_SHOW")
fire("TRADE_SKILL_LIST_UPDATE")
runTimers()
local tailoring = char.professions.Tailoring
assert(tailoring.recipes[2963] and tailoring.recipes[2963].reagents[1].itemID == 2589
    and tailoring.recipes[2963].reagents[1].count == 2, "recipes with reagents")
assert(alts.data.craftableBy[2996][KEY] == "Tailoring", "who can craft what")
state.scanFails = true
fire("TRADE_SKILL_LIST_UPDATE")
runTimers()
assert(char.professions.Tailoring.recipes[2963], "a failed scan keeps the recipes")
state.scanFails = nil
local recipes = state.recipes
state.recipes = {}
fire("TRADE_SKILL_LIST_UPDATE")
runTimers()
assert(char.professions.Tailoring.recipes[2963], "an empty list while loading keeps the recipes")
state.recipes = recipes

-- Cooldowns (ALT-08): recorded with the recipes, counted down, said once when ready.
state.recipes[18560] = { name = "Mooncloth", item = 14342, reagents = { { 14256, 2 } }, cooldown = 3600 }
fire("TRADE_SKILL_LIST_UPDATE")
runTimers()
local mooncloth = char.cooldowns.Mooncloth
assert(mooncloth and mooncloth.profession == "Tailoring" and mooncloth.readyAt == state.now + 3600, "recorded")
assert(not char.cooldowns["Bolt of Linen Cloth"], "recipes without a cooldown are not")
local scope = Data.Scope(alts.data, KEY)
local listed = Data.Cooldowns(scope, nil, { key = "left" })
assert(#listed == 1 and listed[1].left == 3600, "listed")
assert(#Data.Cooldowns(scope, "moon") == 1 and #Data.Cooldowns(scope, "zzz") == 0, "search")
state.output = {}
assert(alts.CooldownReminder() == 0, "nothing ready yet")
state.recipes[18560].cooldown = 0
fire("TRADE_SKILL_LIST_UPDATE")
runTimers()
assert(char.cooldowns.Mooncloth.readyAt <= state.now, "seen ready again: kept, marked ready")
assert(alts.CooldownReminder() == 1 and hasOutput("ready again: Mooncloth"), "said when ready")
assert(alts.CooldownReminder() == 0, "once")
assert(engine:SetOption("AuroAlts", "cooldownReminder", false))
state.recipes[18560].cooldown = 60
fire("TRADE_SKILL_LIST_UPDATE")
runTimers()
state.now = state.now + 61
assert(alts.CooldownReminder() == 0, "off")
assert(engine:SetOption("AuroAlts", "cooldownReminder", true))
-- Unlearned: it goes.
state.recipes[18560] = nil
fire("TRADE_SKILL_LIST_UPDATE")
runTimers()
assert(not char.cooldowns.Mooncloth, "an unlearned recipe's cooldown goes")
state.linked = true
state.open = { professionName = "Alchemy", skillLevel = 300, maxSkillLevel = 300 }
fire("TRADE_SKILL_SHOW")
runTimers()
assert(char.professions.Alchemy == nil, "someone else's linked recipes are not recorded")
state.linked = nil
state.open = { professionName = "Tailoring", skillLevel = 75, maxSkillLevel = 150 }
state.professions = { state.professions[1] }
fire("SKILL_LINES_CHANGED")
assert(char.professions.Mining == nil and char.professions.Tailoring, "an unlearned profession goes")
local before = state.professions
state.professions = {}
fire("SKILL_LINES_CHANGED")
assert(char.professions.Tailoring, "an empty profession list removes nothing")
state.professions = before

-- Mail -------------------------------------------------------------------------------------------

state.inbox = { { money = 50000, days = 2 }, { items = { { 2592, 7 } }, days = 20 } }
fire("MAIL_SHOW")
fire("MAIL_INBOX_UPDATE")
assert(char.mail[2592] == 7 and char.mailMoney == 50000 and char.mailExpires == state.now + 2 * 86400,
    "the mailbox, its gold and the soonest expiry")
fire("MAIL_CLOSED")
state.inbox = {}
fire("MAIL_INBOX_UPDATE")
assert(char.mail[2592] == 7, "not read once closed")

-- Another character, as if recorded on its own login.
local ALT = "Alt-Test Realm"
alts.data.chars[ALT] = { class = "WARRIOR", level = 70, faction = "Alliance", gold = 50000000, lastSeen = state.now - 3600,
    bags = { [2589] = 10 }, bank = {}, equipped = {}, mail = {}, currencies = { [42] = { name = "Badge", quantity = 9 } },
    professions = { Tailoring = { skill = 20, max = 75, recipes = {} } }, goldHistory = { [990] = 40000000 },
    lockouts = {}, maxLevel = true, xpMax = 0 }
state.sendItems, state.sendMoney = { { 2589, 4 } }, 10000
env.SendMail("alt", "Subject", "")
assert(state.sent[1] == "alt" and alts.outgoing and alts.outgoing.key == ALT, "a bare name is the sender's realm")
fire("MAIL_FAILED")
assert(alts.outgoing == nil, "a failed send is dropped")
env.SendMail("Alt", "Subject", "")
fire("MAIL_SEND_SUCCESS")
local alt = alts.data.chars[ALT]
assert(alt.mail[2589] == 4 and alt.mailMoney == 10000 and alt.mailExpires == state.now + 30 * 86400,
    "mail to an alt waits in its mailbox")
env.SendMail("Alt-Other Realm", "Subject", "")
assert(alts.outgoing == nil, "a same-named character elsewhere is not ours")
env.SendMail("Test Character", "Subject", "")
assert(alts.outgoing == nil, "mail to yourself is not counted")
env.SendMail("Alt-Test", "Subject", "")
assert(alts.outgoing == nil, "a name only like an alt's is someone else")

-- Lockouts, gold and logout ----------------------------------------------------------------------

fire("UPDATE_INSTANCE_INFO")
assert(#char.lockouts == 1 and char.lockouts[1].name == "Molten Core" and char.lockouts[1].progress == 4
    and char.lockouts[1].resetAt == state.now + 3600 * 30, "lockouts with progress and reset")
fire("BOSS_KILL")
assert(state.raidInfo == 2, "a boss kill asks for lockouts again")
state.money = 1334567
fire("PLAYER_MONEY")
assert(char.gold == 1334567 and Data.GoldDelta(char, 7) == nil, "gold, no older reading yet")
-- The client's amount settles after the event, or changes in a fight without one.
state.money = 1334000
fire("PLAYER_MONEY")
state.money = 1334567
runTimers()
assert(char.gold == 1334567 and char.goldHistory[math.floor(state.now / 86400)] == 1334567,
    "read again a moment after the event")
state.money = 1334600
fire("PLAYER_REGEN_ENABLED")
runTimers()
assert(char.gold == 1334600, "read again after a fight")
state.money = 1334567
fire("PLAYER_MONEY")
runTimers()
char.goldHistory[990] = 1000000
assert(Data.GoldDelta(char, 7) == 334567, "the change since a week ago")
state.money = 0
state.now = state.now + 60
fire("PLAYER_LOGOUT")
assert(char.gold == 1334567 and char.lastSeen == state.now and char.restSeen == state.now,
    "logout stamps the time only (Forever clears money first)")
state.money = 1334567

-- Item tooltips ----------------------------------------------------------------------------------

showItem(2589)
assert(hasTip("Test Character = 25") and hasTip("Alt = 14") and hasTip("Account total = 39"), "who holds it")
assert(hasTip("(bags)") and hasTip("bags 10, mail 4"), "and where")
showItem(2996)
assert(hasTip("Craftable by:") and hasTip("Materials on the account for 19 crafts"), "crafters and materials")
showItem(4345)
assert(hasTip("Recipe for Tailoring 30") and hasTip("Can learn") and hasTip("Needs 30"), "who can learn a recipe")
showItem(2589, otherTip)
assert(#state.tooltip == 0, "only the item and chat-link tooltips")
for i = 1, 3 do
    alts.data.chars["Bank" .. i .. "-Test Realm"] = { class = "PRIEST", bags = { [2589] = i }, bank = {}, equipped = {},
        mail = {}, currencies = {}, professions = {}, goldHistory = {}, lockouts = {} }
end
showItem(2589)
assert(hasTip("Your characters") and hasTip("Hold Shift"), "compact above three characters")
state.shift = true
showItem(2589)
assert(hasTip("Bank3 = 3") and not hasTip("Hold Shift"), "Shift shows them all")
state.shift = false
state.refreshed = 0
tip:Show()
fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
assert(state.refreshed == 1, "pressing Shift redraws the shown item tooltip")
assert(engine:SetOption("AuroAlts", "tooltipDetail", "full"))
showItem(2589)
assert(hasTip("Bank1 = 1"), "always full")
-- A window about your characters' items lists everyone, whatever the settings.
assert(engine:SetOption("AuroAlts", "tooltipDetail", "compact"))
assert(engine:SetOption("AuroAlts", "tooltipCounts", false))
tip:SetOwner({ fullAltCounts = true })
for _, post in ipairs(state.postCalls) do post.fn(tip, { id = 2589 }) end
assert(hasTip("Bank1 = 1") and not hasTip("Hold Shift"), "marked rows get the full list")
assert(engine:SetOption("AuroAlts", "tooltipCounts", true))
assert(engine:SetOption("AuroAlts", "tooltipDetail", "full"))
assert(engine:SetOption("AuroAlts", "tooltipCounts", false))
showItem(2589)
assert(not hasTip("Bank1"), "counts off")
assert(engine:SetOption("AuroAlts", "tooltipCounts", true))
assert(engine:SetOption("AuroAlts", "tooltipInCombat", false))
state.combat = true
showItem(2589)
assert(not hasTip("Bank1"), "kept out of combat tooltips")
state.combat = false
showItem(2589)
assert(hasTip("Bank1"), "back after combat")
assert(engine:SetOption("AuroAlts", "tooltipInCombat", true))
alts.data.chars["Bank1-Test Realm"].faction = "Horde"
assert(engine:SetOption("AuroAlts", "tooltipFaction", "same"))
showItem(2589)
assert(not hasTip("Bank1") and hasTip("Bank2"), "current faction only")
assert(engine:SetOption("AuroAlts", "tooltipFaction", "all"))
showItem(secret)
assert(#state.tooltip == 0, "a restricted item ID adds nothing")
for i = 1, 3 do alts.data.chars["Bank" .. i .. "-Test Realm"] = nil end

-- Reads that fail keep the record -------------------------------------------------------------

local getID = env.GetInventoryItemID
env.GetInventoryItemID = function(_, slot) if slot == 1 then return secret end return getID(_, slot) end
fire("PLAYER_EQUIPMENT_CHANGED")
assert(char.equipped[2771] == 1, "an unreadable worn slot keeps the record")
env.GetInventoryItemID = getID
local xpRead = env.UnitXPMax
env.UnitXPMax = function() return secret end
fire("PLAYER_XP_UPDATE")
assert(char.xpMax == 1000, "unreadable experience keeps the last value")
env.UnitXPMax = xpRead
local savedInfo = env.GetSavedInstanceInfo
env.GetSavedInstanceInfo = function() return secret end
fire("UPDATE_INSTANCE_INFO")
assert(#char.lockouts == 1, "an unreadable lockout keeps the list")
env.GetSavedInstanceInfo = savedInfo
state.inbox = { { items = { { 2592, 1 } } } }
local inboxItem = env.GetInboxItem
env.GetInboxItem = function() return secret end
fire("MAIL_SHOW")
fire("MAIL_INBOX_UPDATE")
assert(char.mail[2592] == 7, "an unreadable attachment keeps the mailbox")
env.GetInboxItem = inboxItem
fire("MAIL_CLOSED")
local profInfo = env.GetProfessionInfo
env.GetProfessionInfo = function(i) if i == 2 then return secret end return profInfo(i) end
state.professions = { before[1], { "Herbalism", 1, 1, 75 } }
char.professions.Herbalism = { skill = 5, max = 75, recipes = {}, listed = true }
fire("SKILL_LINES_CHANGED")
assert(char.professions.Herbalism, "an unreadable profession is not taken as unlearned")
env.GetProfessionInfo = profInfo
state.professions = { before[1] }
char.professions.Herbalism = nil
local recipeInfo = env.C_TradeSkillUI.GetRecipeInfo
env.C_TradeSkillUI.GetRecipeInfo = function(id) if id == 3914 then return secret end return recipeInfo(id) end
fire("TRADE_SKILL_LIST_UPDATE")
runTimers()
assert(char.professions.Tailoring.recipes[3914], "an unreadable recipe keeps the recorded list")
env.C_TradeSkillUI.GetRecipeInfo = recipeInfo
local fresh = { goldHistory = {} }
Data.RecordGold(fresh)
assert(next(fresh.goldHistory) == nil, "no gold read, no reading recorded")
local pos = Data.ParseLines({ { leftText = secret }, { leftText = "Requires Tailoring (30)" } })
assert(pos == "Tailoring", "restricted tooltip text is skipped")

-- Item names that load later ---------------------------------------------------------------------

state.bags[0][2][5] = { 16000, 1 }
fire("BAG_UPDATE_DELAYED")
assert(char.bags[16000] == 1 and alts.data.items[16000] == nil and state.loads[#state.loads] == 16000,
    "a name still loading is requested")
items[16000].loading = nil
fire("ITEM_DATA_LOAD_RESULT", 16000, true)
assert(alts.data.items[16000][1] == "Formula: Unknown", "and filled in when it arrives")
fire("ITEM_DATA_LOAD_RESULT", 2996, true)
assert(alts.data.items[2996] == nil, "items nobody holds are not cached")

-- The window -------------------------------------------------------------------------------------

command("")
local frame = Window.frame
assert(frame and frame:IsShown(), "/auro alts opens the window")
assert(#Window.charList.items == 3 and Window.charList.items[1].key == "ALL" and Window.charList.items[2].key == KEY,
    "All characters, then the current character first")
assert(Window.state.tab == "overview" and #Window.rows == 2, "the overview lists both characters")
assert(frame.bannerName.text == "All characters", "the account banner")
Window.SelectTab("items")
assert(alts.data.view.tab == "items", "the tab is remembered")
local function rowFor(name)
    for _, row in ipairs(Window.rows) do
        if row.plain == name or (row.cells[1] or ""):find(name, 1, true) then return row end
    end
end
assert(rowFor("Linen Cloth").cells[2] == "2" and rowFor("Linen Cloth").cells[7] == "39", "items across characters")
frame.search:SetText("wool")
assert(#Window.rows == 1 and rowFor("Wool Cloth"), "search")
frame.search:SetText("")
frame.location:Click()
assert(Window.state.location == 2 and not rowFor("Tin Ore"), "bags only")
for _ = 1, 4 do frame.location:Click() end
assert(Window.state.location == 1, "back to everywhere")
Window.SortBy("total")
assert(Window.state.sorts.items.key == "total" and Window.state.sorts.items.desc == true
    and Window.rows[1].plain == "Wool Cloth", "largest first")
Window.SortBy("total")
assert(Window.state.sorts.items.desc == false, "and flips")
for _, tab in ipairs(Window.TABS) do
    Window.SelectTab(tab.id)
    assert(Window.rows, tab.id .. " draws")
end
Window.SelectTab("recipes")
assert(rowFor("Pattern: Brown Linen Robe"), "recipe items on the account")
frame.learnable:Click()
assert(Window.state.learnableOnly and #Window.rows == 1, "can learn only")
frame.learnable:Click()
Window.SelectTab("lockouts")
assert(rowFor("Molten Core") and rowFor("Molten Core").cells[3]:find("Alt", 1, true), "free max-level characters")
Window.SelectTab("professions")
assert(rowFor("Tailoring"), "professions")
char.cooldowns["Transmute: Arcanite"] = { profession = "Alchemy", readyAt = state.now + 90000 }
Window.SelectTab("cooldowns")
assert(rowFor("Transmute: Arcanite") and rowFor("Transmute: Arcanite").cells[4] == "1d 1h", "the Cooldowns tab")
char.cooldowns["Transmute: Arcanite"] = nil
Window.SelectTab("professions")
frame.expandAll:Click()
assert(rowFor("Bolt of Linen Cloth"), "expand all")
-- Each profession once, best skill first, then each recipe once with who knows it.
alt.professions.Tailoring.recipes = { [9001] = { name = "bolt of linen cloth" } }
Window.RefreshContent()
local function rowsWith(text)
    local found = {}
    for _, row in ipairs(Window.rows) do
        if row.cells[1]:lower():find(text, 1, true) then found[#found + 1] = row end
    end
    return found
end
assert(#rowsWith("tailoring") == 1, "one row for the profession")
local head = rowsWith("tailoring")[1]
assert(head.cells[2]:find("Test.*Alt") and head.cells[3] == "75 / 150" and head.bar.value == 0.5, "its characters, best first")
local bolt = rowsWith("bolt of linen cloth")
assert(#bolt == 1 and bolt[1].cells[2]:find("Alt", 1, true) and bolt[1].cells[2]:find("Test", 1, true),
    "one row for the recipe, known by both")
assert(bolt[1].recipe.reagents, "keeps the record with the materials")
Window.SetSearch("bolt of linen")
frame.search.scripts.OnTextChanged(frame.search)
assert(#Window.rows == 2, "a recipe search shows the profession and the recipe")
Window.SetSearch("")
frame.search.scripts.OnTextChanged(frame.search)
for _, row in ipairs(rowsWith("alt")) do
    if row.cells[3] == "20 / 75" then row.onClick(row, "LeftButton") end
end
assert(Window.selected == ALT and rowFor("Tailoring").cells[2] == "20 / 75", "a character's row opens that character")
Window.Select("ALL")
alt.professions.Tailoring.recipes = {}
Window.RefreshContent()
assert(rowsWith("tailoring")[1].cells[1]:find("1 to record", 1, true), "says who is left to record")

-- Hide and forget.
Window.Select(ALT)
assert(frame.bannerName.text:find("Alt-Test Realm", 1, true) and frame.forget:IsShown(), "a character's banner")
frame.hide:Click()
assert(alts.data.hidden[ALT] and Data.TotalGold(alts.data) == 1334567, "hidden from totals")
assert(frame.hide:GetText() == "Unhide", "and can come back")
frame.hide:Click()
assert(not alts.data.hidden[ALT], "shown again")
Window.Select(KEY)
assert(not frame.forget:IsShown(), "the character being played cannot be forgotten here")
Window.Select(ALT)
frame.forget:Click()
assert(alts.data.chars[ALT], "the first click only arms Forget")
frame.forget:Click()
assert(alts.data.chars[ALT] == nil and Window.selected == "ALL", "forgotten")
assert(alts.data.craftableBy[2996][ALT] == nil, "with its crafting")

-- Place and size are kept.
frame.centerX, frame.centerY = 600, 400
frame:GetScript("OnDragStop")(frame)
-- The test screen is small, so the window is fitted at half scale.
assert(alts.data.view.x == 600 - 500 / 0.5 and alts.data.view.y == 400 - 300 / 0.5, "the window's place is remembered")
frame:SetSize(1100, 700)
frame.grip:GetScript("OnMouseUp")(frame.grip)
assert(alts.data.view.w == 1100 and alts.data.view.h == 700, "and its size")
command("show")
assert(not frame:IsShown(), "show toggles")

-- Commands ---------------------------------------------------------------------------------------

alts.data.chars[ALT] = { class = "WARRIOR", gold = 5000000, bags = { [2592] = 2 }, bank = {}, equipped = {}, mail = {},
    currencies = {}, professions = {}, goldHistory = {}, lockouts = {} }
state.output = {}
command("gold")
assert(hasOutput("Alt-Test Realm") and hasOutput("account total: 633g"), "gold per character and the total")
state.output = {}
command("find wool")
assert(hasOutput("Wool Cloth x42"), "find an item")
command("find")
assert(hasOutput("use /auro alts find"), "find needs a name")
command("hide alt")
assert(alts.data.hidden[ALT], "hide by short name")
command("hide alt")
assert(not alts.data.hidden[ALT], "and show again")
command("hide nobody")
assert(hasOutput("no character called nobody"), "an unknown name")
alts.data.chars["Alt-Other Realm"] = { class = "ROGUE", bags = {}, bank = {}, equipped = {}, mail = {}, currencies = {},
    professions = {}, goldHistory = {}, lockouts = {} }
alts.data.chars[ALT] = nil
alts.data.chars["Alt-Third Realm"] = alts.data.chars["Alt-Other Realm"]
command("hide alt")
assert(hasOutput("more than one character is called alt"), "an ambiguous name")
alts.data.chars["Alt-Third Realm"] = nil
local function shownDialog()
    for _, made in ipairs(created) do
        if made.accept and made.cancel and made:IsShown() then return made end
    end
end
command("delete alt")
local confirm = shownDialog()
assert(confirm and alts.data.chars["Alt-Other Realm"], "delete asks first")
confirm.cancel:Click()
assert(alts.data.chars["Alt-Other Realm"] and not confirm:IsShown(), "cancel keeps it")
command("delete alt-other realm")
confirm = shownDialog()
assert(confirm, "a full name asks too")
confirm.accept:Click()
assert(alts.data.chars["Alt-Other Realm"] == nil, "and forgets on accept")
command("minimap")
assert(alts.data.minimap.hide == true and not icon:GetMinimapButton("AuroAlts"):IsShown(), "minimap button hidden")
command("minimap")
assert(alts.data.minimap.hide == false and icon:GetMinimapButton("AuroAlts"):IsShown(), "and shown")
command("recipes")
assert(frame:IsShown() and Window.state.tab == "recipes", "recipes opens that tab")
command("lockouts")
assert(Window.state.tab == "lockouts", "lockouts too")
command("cooldowns")
assert(Window.state.tab == "cooldowns", "and cooldowns")
command("nonsense")
assert(hasOutput("use /auro alts [show]"), "usage")
frame:Hide()

-- Repair -----------------------------------------------------------------------------------------

local damaged = {
    chars = { Good = { bags = { [2589] = 3, [2592] = -1, nope = 4 }, professions = { Tailoring = "x" }, bank = "bad" },
        Broken = "text", [5] = {} },
    items = { [2589] = { "Linen Cloth" }, [9999] = { "Orphan" } }, hidden = { Gone = true }, view = 3,
    craftableBy = { [2996] = { Good = "Tailoring", Gone = "Tailoring" }, [1] = "bad" },
}
local fixed = Data.Repair(damaged)
assert(#fixed > 0 and damaged.damaged and #damaged.damaged == 3, "damaged records are set aside")
local kept = {}
for _, entry in ipairs(damaged.damaged) do kept[entry.key] = entry.value end
assert(kept.Broken == "text" and kept["Good.professions.Tailoring"] == "x", "with their contents")
local twice = { chars = "oops", damaged = "old" }
Data.Repair(twice)
assert(twice.damaged[1].value == "old" and twice.damaged[2].value == "oops", "even a damaged list of damaged records")
assert(damaged.chars.Good.bags[2589] == 3 and damaged.chars.Good.bags[2592] == nil and damaged.chars.Good.bags.nope == nil,
    "bad counts dropped, good ones kept")
assert(type(damaged.chars.Good.bank) == "table" and damaged.chars.Good.professions.Tailoring == nil, "fields fixed one by one")
assert(damaged.items[2589] and damaged.items[9999] == nil, "unused item names dropped")
assert(damaged.hidden.Gone == nil and damaged.craftableBy[2996].Gone == nil and damaged.craftableBy[1] == nil,
    "links to missing characters dropped")
assert(type(damaged.view) == "table" and damaged.minimap.minimapPos == 220, "tables restored")
local whole = { chars = "oops" }
Data.Repair(whole)
assert(type(whole.chars) == "table" and whole.damaged[1].value == "oops", "even the record list is kept")
Data.Repair(alts.data)
assert(alts.data.chars[KEY], "repair keeps good records")
local settings = { tooltipCounts = "yes", tooltipDetail = "huge", tooltipFaction = 1 }
alts.RepairSettings(settings)
assert(settings.tooltipCounts == true and settings.tooltipDetail == "auto" and settings.tooltipFaction == "all",
    "settings repaired")

-- Profiles ---------------------------------------------------------------------------------------

assert(engine:SetOption("AuroAlts", "tooltipDetail", "compact"))
assert(engine:CreateProfile("Second"))
assert(engine:SetProfile("Second"))
runTimers()
assert(not alts.active and not icon:GetMinimapButton("AuroAlts"):IsShown(), "a new profile has AuroAlts off")
assert(alts.data.chars[KEY], "records are not part of a profile")
assert(engine:SetModuleEnabled("AuroAlts", true))
runTimers()
assert(alts.db.tooltipDetail == "auto", "the new profile's settings")
assert(engine:SetProfile("Default"))
runTimers()
assert(alts.active and alts.db.tooltipDetail == "compact", "back to the first profile")

-- Another computer -------------------------------------------------------------------------------

local Share = alts.Share
local exported = assert(Share.Export(alts.data))
assert(exported:sub(1, 7) == "!AURO1!" and Share.Export(alts.data) == exported, "export is stable text")
-- The other computer knows a character this one lacks, an older copy of one,
-- a newer copy of another, and its own copy of the one being played.
local other = Share.Read(exported)
assert(other and other.chars[KEY], "a string reads back")
local function record(seen, gold)
    return { class = "MAGE", lastSeen = seen, gold = gold, bags = { [2589] = 2 }, bank = {}, equipped = {}, mail = {},
        currencies = {}, professions = {}, goldHistory = {}, lockouts = {} }
end
local here = { chars = { Old = record(100, 1), Fresh = record(900, 2), [KEY] = record(1, 3) }, craftableBy = {
    [2996] = { Old = "Tailoring" } }, items = { [2589] = { "Linen Cloth", 1 } }, hidden = {}, recipeInfo = {} }
Data.Repair(here)
local there = { kind = "alts", format = 1, chars = { Old = record(500, 10), Fresh = record(800, 20), New = record(50, 30),
    [KEY] = record(9999, 40), ["Bad|Name"] = record(1, 1) }, craftableBy = { [2996] = { New = "Tailoring" },
    [3000] = { Old = "Cooking" } }, items = { [2589] = { "Wrong" }, [4306] = { "Silk Cloth", 1 } },
    hidden = { New = true, Fresh = true } }
there.chars.New.bags[4306] = 1
local added, updated, unchanged = Share.Merge(here, there, KEY)
assert(added == 1 and updated == 1 and unchanged == 1, "merge counts: " .. added .. updated .. unchanged)
assert(here.chars.Old.gold == 10 and here.chars.Fresh.gold == 2 and here.chars.New.gold == 30,
    "the most recently seen record wins")
assert(here.chars[KEY].gold == 3 and here.chars["Bad|Name"] == nil, "the played character and bad names are left alone")
assert(here.craftableBy[2996].Old == nil and here.craftableBy[2996].New == "Tailoring"
    and here.craftableBy[3000].Old == "Cooking", "crafters follow the records taken")
assert(here.items[2589][1] == "Linen Cloth" and here.items[4306][1] == "Silk Cloth", "item names only fill gaps")
assert(here.hidden.New and not here.hidden.Fresh, "a hidden new character stays hidden; existing choices stay")
there.chars.Old.lastSeen = 500
assert(select(1, Share.Merge(here, there, KEY)) == 0, "importing twice adds nothing")
assert(Share.Read("nonsense") == nil and select(2, Share.Read("nonsense")):find("alt data string"), "not a string")
local profileText = assert(engine:ExportProfile())
assert(select(2, Share.Read(profileText)):find("profile string"), "a profile string is pointed at Profiles")
local ok, message = Share.Import(exported)
assert(ok and message:find("already up to date"), "importing this computer's own string changes nothing")
command("export")
local share = env.AuroEngineShare
assert(share:IsShown() and share.text:GetText():gsub("%s", "") == Share.Export(alts.data), "the window shows the string")
assert(Share.Import(share.text:GetText()), "and what it shows imports")
local realExport = Share.Export
Share.Export = function() return nil, "It broke." end
command("export")
Share.Export = realExport
assert(share:IsShown() and share.text:GetText() == "It broke.", "a failed export says why in the window")
command("import")
-- The compact form carries everything but what the client can look up.
local before = { chars = { ["A - R"] = { lastSeen = 5, bags = { [2589] = 20, [2592] = 1 }, bank = {}, mail = {},
    equipped = {}, professions = { Tailoring = { skill = 5, recipes = {
        [2963] = { recipeID = 2963, name = "Bolt; of Cloth", itemID = 2996, icon = 7, reagents = { { itemID = 2589, count = 2 } } },
        [7418] = { recipeID = 7418, name = "Enchant Bracer", icon = 9 },
        Named = { recipeID = "Named", name = "Named" } } } } } },
    items = { [2589] = { "Linen Cloth", 1 } }, craftableBy = {}, recipeInfo = {}, hidden = {} }
local after = assert(Share.Read(Share.Export(before)))
local a = after.chars["A - R"]
assert(a.bags[2589] == 20 and a.bags[2592] == 1 and next(a.bank) == nil and a.lastSeen == 5)
local recipes = a.professions.Tailoring.recipes
assert(recipes[2963].name == "Bolt; of Cloth" and recipes[2963].itemID == 2996 and recipes[2963].icon)
assert(recipes[2963].reagents[1].itemID == 2589 and recipes[2963].reagents[1].count == 2)
assert(recipes[7418].icon == 9 and recipes[7418].itemID == nil and recipes[7418].reagents == nil)
assert(recipes.Named.name == "Named" and a.professions.Tailoring.known == nil)
assert(after.craftableBy[2996]["A - R"] == "Tailoring" and before.chars["A - R"].bags[2589] == 20, "the records are untouched")
-- Strings made before the compact form still import.
local codec = engine.ProfileShare
local old = assert(Share.Read(codec.Encode(codec.Serialize({ kind = "alts", format = 1, chars = before.chars,
    items = before.items }))))
assert(old.chars["A - R"].bags[2589] == 20 and old.items[2589][1] == "Linen Cloth")

-- Off --------------------------------------------------------------------------------------------

command("")
assert(frame:IsShown(), "open before turning off")
tip:SetOwner(env.UIParent)
tip:Show()
command("disable")
assert(not alts.active and not frame:IsShown(), "off closes the window")
assert(engine.Layout:GetShared("altInventories") == nil, "the provider goes when off")
assert(tip:IsShown(), "and leaves other tooltips alone")
state.output = {}
command("gold")
assert(hasOutput("turn AuroAlts on first") and not hasOutput("account total"), "commands wait for it to be on")
command("delete test character")
assert(alts.data.chars[KEY], "nothing is forgotten while off")
assert(not icon:GetMinimapButton("AuroAlts"):IsShown(), "and hides the minimap button")
state.money = 99
fire("PLAYER_MONEY")
assert(char.gold == 1334567, "no recording while off")
showItem(2589)
assert(#state.tooltip == 0, "no tooltip lines while off")
state.sendItems = { { 2589, 1 } }
alts.data.chars[ALT] = { class = "WARRIOR", bags = {}, bank = {}, equipped = {}, mail = {}, currencies = {},
    professions = {}, goldHistory = {}, lockouts = {} }
env.SendMail("Alt", "", "")
assert(alts.outgoing == nil, "no mail capture while off")
command("enable")
runTimers()
assert(alts.active and char.gold == 99, "on again records at once")
-- AuroBags reads other characters' bags through the shared provider.
local provider = engine.Layout:GetShared("altInventories")
local others, lookup, open = provider()
assert(others[1].equipped and others[1].mail, "worn gear and mail too")
open(ALT, "Linen", "bank")
assert(frame:IsShown() and alts.Window.selected == ALT and alts.Window.state.tab == "items"
    and alts.Window.state.search == "linen" and frame.location:GetText() == "Bank only", "opens on that inventory")
open("ALL", "", "all")
assert(alts.Window.selected == "ALL" and alts.Window.state.search == nil and alts.Window.state.location == 1)
assert(#others >= 1 and others[1].key == ALT and others[1].bags and lookup(2589), "the inventories provider")
for _, other in ipairs(others) do assert(other.key ~= KEY, "not the character played") end
alts.Tooltip.Install()
assert(#state.postCalls == 1, "the post-call is never registered twice")
assert(#state.errors == 0, "no errors: " .. tostring(state.errors[1]))

print("AuroAlts: records, bags and bank, currencies, professions, mail, lockouts, tooltips, window, launcher, "
    .. "commands, repair and profiles passed")

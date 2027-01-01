-- AuroBags: settings, repair, commands and module registration (/auro bags).
-- Model.lua reads the bags, Slot.lua draws one slot, Filters.lua has the
-- search and tabs, Leftovers.lua the finished quest marks, Groups.lua the groups and headings, Roles.lua Blizzard's
-- bag roles, Menu.lua the menus, Window.lua the window and its open state,
-- Actions.lua sorting and junk.
local addonName, bags = ...
local engine = AuroEngine
_G.AuroBags = bags
bags.name = addonName
local db, handle

-- min, max (whole numbers).
local LIMITS = { slotSize = { 24, 48 }, spacing = { 0, 8 }, perRow = { 6, 24 }, fontSize = { 8, 16 } }

-- Defaults. The bank view and restock are off by default: Blizzard's bank is
-- then exactly as before.
local defaults = {
    compact = true, collapseEmpty = false, order = "bag", group = "kind", packGroups = true,
    groupOrder = {}, ownGroups = {}, itemGroups = {}, tabs = true, customTabs = {},
    showKeyring = false, itemLevel = true, qualityBorders = true, bagBar = true, setMarkers = true,
    upgradeMarks = true, questDoneMarks = true, questieList = true,
    bagMarks = true, bagTypeArt = true,
    autoSellJunk = false, protectedJunk = {}, markedJunk = {}, reverseSort = false, bankView = false,
    restock = false,
    slotSize = 36, spacing = 2, perRow = 10, fontSize = 11,
    -- Aurochs: left of bars 4 and 5 (as in Classic), above the target, focus
    -- and their targets, which reach 1500 across a 1920-wide screen.
    position = { point = "BOTTOMRIGHT", relPoint = "BOTTOMRIGHT", x = -98, y = 330 },
}
bags.defaults = defaults

-- The window's spot by layout. Blizzard's bags open in a column at the right
-- edge, above the bag bar: AuroUI's single window sits there, left of bars 4
-- and 5; in Modern it rises clear above the focus and target of target.
local positions = {
    aurochs = defaults.position,
    classic = { point = "BOTTOMRIGHT", relPoint = "BOTTOMRIGHT", x = -105, y = 132 },
    modern = { point = "BOTTOMRIGHT", relPoint = "BOTTOMRIGHT", x = -105, y = 347 },
}

local function say(text) print("AuroBags: " .. text) end
bags.Say = say

-- Repair ----------------------------------------------------------------------------------------

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, inner in pairs(value) do result[key] = copy(inner) end
    return result
end

-- The restock list: item ID -> a whole count above 0, per character.
local function repairRestock(store)
    local char = type(store) == "table" and store.char
    if type(char) ~= "table" then return end
    if type(char.restock) ~= "table" then char.restock = {} return end
    for key, value in pairs(char.restock) do
        if type(key) ~= "number" or key < 1 or key % 1 ~= 0 or type(value) ~= "number" or value < 1 or value % 1 ~= 0 then
            char.restock[key] = nil
        end
    end
end

-- Keeps the entries of an item ID table whose value is valid (true by default).
local function repairSet(set, valid)
    local bad = false
    for key, value in pairs(set) do
        if type(key) ~= "number" or key < 1 or key % 1 ~= 0
            or not (valid and valid(value) or not valid and value == true) then
            set[key] = nil
            bad = true
        end
    end
    return bad
end

local function repair(saved)
    local fixed = {}
    local function restore(key)
        saved[key] = copy(defaults[key])
        fixed[#fixed + 1] = key
    end
    -- Keeps the entries of a list that keep returns something for.
    local function repairList(key, keep)
        if type(saved[key]) ~= "table" then return restore(key) end
        local kept, count = {}, 0
        for _ in pairs(saved[key]) do count = count + 1 end
        for _, entry in ipairs(saved[key]) do kept[#kept + 1] = keep(entry) end
        if #kept == count then return end
        fixed[#fixed + 1] = key
        for entry in pairs(saved[key]) do saved[key][entry] = nil end
        for i, entry in ipairs(kept) do saved[key][i] = entry end
    end
    for key, range in pairs(LIMITS) do
        local value = saved[key]
        if type(value) ~= "number" or value ~= value or value < range[1] or value > range[2] or value % 1 ~= 0 then
            restore(key)
        end
    end
    -- Development builds had the groups as an order of their own.
    if saved.order == "sections" then saved.order, saved.group = "type", "kind" end
    for key, choices in pairs({ order = bags.ORDERS, group = bags.GROUPINGS }) do
        local valid = false
        for _, choice in ipairs(choices) do valid = valid or choice.value == saved[key] end
        if not valid then restore(key) end
    end
    for key, value in pairs(defaults) do
        if type(value) == "boolean" and type(saved[key]) ~= "boolean" then restore(key) end
    end
    for _, key in ipairs({ "protectedJunk", "markedJunk" }) do
        if type(saved[key]) ~= "table" then
            restore(key)
        elseif repairSet(saved[key]) then
            fixed[#fixed + 1] = key
        end
    end
    repairList("customTabs", function(tab)
        if type(tab) == "table" and type(tab.label) == "string" and tab.label ~= ""
            and type(tab.query) == "string" and tab.query ~= "" then
            return { label = tab.label, query = tab.query }
        end
    end)
    repairList("ownGroups", function(group)
        if type(group) == "table" and type(group.label) == "string" and group.label ~= ""
            and type(group.query) == "string" then
            return { label = group.label, query = group.query }
        end
    end)
    repairList("groupOrder", function(key) return type(key) == "string" and key or nil end)
    if type(saved.itemGroups) ~= "table" then
        restore("itemGroups")
    elseif repairSet(saved.itemGroups, function(value) return type(value) == "string" end) then
        fixed[#fixed + 1] = "itemGroups"
    end
    if not engine.Layout:IsValidPosition(saved.position) then restore("position") end
    if #fixed > 0 then
        engine.Log:Warn(addonName, "settings.repair", "Restored defaults for damaged settings: "
            .. table.concat(fixed, ", ") .. ".")
    end
    return fixed
end
bags.Repair = function(_, saved) return repair(saved) end

-- Applying --------------------------------------------------------------------------------------

-- Turns the window on or off; with no argument, applies changed settings.
function bags:Apply(on)
    if on ~= nil then self.active = on and true or false end
    if not self.active then
        self:StopSelling()
        if self.window then
            self.syncing = true
            self.window:Hide()
            self.syncing = nil
        end
        self.inverted = false
        return
    end
    self:HookBlizzard()
    self:InstallTooltip()
    -- Built while it is safe (AuroBags turns on out of combat), so the
    -- buttons exist before the bags are first opened.
    local fresh = self.window == nil
    self:CreateWindow()
    if fresh then self:Rebuild() else
        self:PlaceWindow()
        self:Restyle()
    end
    self:Sync()
end

-- The panel's Bags readout and /auro bags toggle (review fix 2).
local function toggle()
    if not bags.active then return false end
    return bags:Toggle()
end
bags.ToggleWindow = toggle

-- Commands --------------------------------------------------------------------------------------

local function active()
    if bags.active then return true end
    say("turn AuroBags on first.")
    return false
end

-- An item ID, or the ID in an item link.
local function itemOf(text)
    local id = tonumber(text) or tonumber(text:match("item:(%d+)") or "")
    return id, text:match("|h%[.-%]|h") and text or nil
end

local function resetPosition()
    db.position = copy(engine.Layout:ResolveDefault(positions))
    bags:PlaceWindow()
    say("the bags are back in their default spot.")
end

local function onCommand(rest)
    local command, argument = rest:match("^(%S*)%s*(.-)%s*$")
    command = (command or ""):lower()
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
    elseif command == "" or command == "toggle" then
        if active() then toggle() end
    elseif command == "alts" or command == "others" then
        if active() then bags:ShowOthers(argument) end
    elseif command == "sort" then
        if active() then bags:Sort() end
    elseif command == "selljunk" or command == "sell" then
        if active() then bags:SellJunk() end
    elseif command == "junk" then
        local id, link = itemOf(argument)
        if not id then return say("use /auro bags junk <item ID or link>.") end
        if active() then bags:ToggleJunk(id, link) end
    elseif command == "protect" then
        if active() then bags:ToggleJunkProtection(argument) end
    elseif command == "reset" then
        resetPosition()
    elseif command == "group" then
        local name, query = argument:match("^(.-)%s*=%s*(.+)$")
        if active() then
            local key, problem = bags:AddGroup(name or argument, query)
            say(key and string.format("made the %s group. %s", bags:GroupLabel(key), query
                and "It holds what that search finds."
                or "It shows once something is in it: pick up an item and drop it on the Group button.")
                or problem)
        end
    elseif command == "ungroup" then
        if active() then
            local removed = bags:RemoveGroup(argument)
            say(removed and ("removed the " .. removed .. " group.") or "you have no group with that name.")
        end
    elseif command == "deposit" then
        if active() then bags:MoveShown("in") end
    elseif command == "withdraw" or command == "take" then
        if active() then bags:MoveShown("out") end
    elseif command == "restock" then
        local first, count = argument:match("^(.-)%s+(%d+)$")
        if argument == "" then
            if active() then bags:Restock() end
        elseif argument:lower() == "list" then
            local lines = bags:RestockLines()
            if #lines == 0 then return say("the restock list is empty.") end
            say("restock list: " .. table.concat(lines, ", ") .. ".")
        elseif argument:lower() == "clear" then
            bags:ClearRestock()
            say("the restock list is cleared.")
        elseif first then
            local id = itemOf(first)
            local kept = bags:SetRestock(id, count)
            if kept then
                say(string.format("restock %s to %d.", bags.ItemLabel(id), kept))
            elseif kept == nil and id and tonumber(count) == 0 then
                say(string.format("%s is off the restock list.", bags.ItemLabel(id)))
            end
        else
            say("use /auro bags restock [<item ID or link> <count> | list | clear].")
        end
    else
        say("use /auro bags [toggle], sort, group <name> [= <search>], ungroup <name>, selljunk, junk <item>, "
            .. "protect <item ID>, deposit, withdraw, restock, alts [name], reset, enable or disable.")
    end
end

-- Settings --------------------------------------------------------------------------------------

local function restyle() if bags.active then bags:Restyle() end end
local function rebuild()
    if not bags.active then return end
    if bags.window and bags.window:IsShown() then bags:Rebuild() elseif bags.window then
        bags.stale = true
        bags:RefreshOthers()
    end
end

local function setting(entry)
    entry.apply = entry.apply or rebuild
    return entry
end

local function needsCompact(entry)
    entry.disabled = function() return not db.compact end
    entry.disabledReason = "Turn on One-bag compression first."
    return setting(entry)
end

local function range(key, label, step, description)
    return setting({ type = "range", key = key, label = label, min = LIMITS[key][1], max = LIMITS[key][2],
        step = step or 1, description = description, apply = restyle })
end

-- Sections follow the settings rules (dev/tests/menus.lua): General, the bag's own parts, then Size and layout.
local settings = {
    { type = "header", label = "General" },
    setting({ type = "toggle", key = "compact", label = "One-bag compression",
      description = "Items first, then the empty slots. Nothing moves in your bags." }),
    needsCompact({ type = "toggle", key = "collapseEmpty", label = "Collapse empty slots",
      description = "One empty slot per kind of bag, with the free count on it." }),
    needsCompact({ type = "select", key = "group", label = "Group items", choices = bags.GROUPINGS,
      description = "By kind: under headings (Equipment, Food and drink, Consumables, Trade goods, Quest, Other, "
          .. "Junk) and your own groups. By bag: each bag under its name and what it is used for. The View "
          .. "button in the bag window has the same choices, and arranges the groups." }),
    needsCompact({ type = "select", key = "order", label = "Order", choices = bags.ORDERS,
      description = "The order of the items, inside each group too. By type: weapons, armor, consumables, trade "
          .. "goods and so on; junk last. The order holds still in combat." }),
    needsCompact({ type = "toggle", key = "packGroups", label = "Small groups side by side",
      description = "Groups that fit share a row, so the window stays shorter." }),
    { type = "button", label = "Reset the groups", confirm = true,
      description = "Forgets your own groups, their order and the items you put in a group. Junk marks stay.",
      action = function() bags:ResetGroups() end },
    setting({ type = "toggle", key = "tabs", label = "Filter tabs",
      description = "Gear, Consumables, Trade, Quest and Junk, and your own saved searches. "
          .. "Grouped by kind, only your saved searches show: the headings do the rest." }),
    setting({ type = "toggle", key = "bagBar", label = "Bag bar",
      description = "Hover a bag to light its slots; right-click to choose what goes in it (Blizzard's bag "
          .. "roles, which Sort follows); drag to swap bags out of combat." }),
    setting({ type = "toggle", key = "showKeyring", label = "Show the keyring",
      description = "The keyring's slots after your bags.",
      hidden = function() return bags.KEYRING == nil end }),
    { type = "header", label = "Item cues" },
    setting({ type = "toggle", key = "itemLevel", label = "Item level on gear",
      description = "Weapons and armor show their item level on the slot." }),
    setting({ type = "toggle", key = "qualityBorders", label = "Quality borders",
      description = "Slots take the color of the item's quality: green, blue, purple and so on." }),
    setting({ type = "toggle", key = "setMarkers", label = "Equipment set markers",
      description = "A blue line along the top of items in one of your equipment sets. "
          .. "Search \"set\" to find them.", apply = restyle }),
    setting({ type = "toggle", key = "bagMarks", label = "Mark special bags",
      description = "A colored bar and letter on items in a reagent, herb or other special bag (R reagent, H herb, "
          .. "E enchanting, P other professions, S soul, A ammo). Removing those items frees no normal space." }),
    setting({ type = "toggle", key = "bagTypeArt", label = "Bag type behind empty slots",
      description = "Empty slots in a special bag show that bag's picture, faint, in place of the theme's bull. "
          .. "Normal slots keep the bull." }),
    setting({ type = "toggle", key = "upgradeMarks", label = "Upgrade arrows",
      description = "A green arrow on gear with a higher item level than what you wear in that slot. Only gear "
          .. "you can wear. Junk, lighter armor than you wear there and gear that only loses stats get none. "
          .. "Search \"upgrade\" to find them." }),
    setting({ type = "toggle", key = "questDoneMarks", label = "Finished quest marks",
      description = "A green check mark on quest items this character has no more use for: every quest they "
          .. "are for is finished. Only a hint: AuroBags never sells or deletes them for it. Search "
          .. "\"finished\" to find them." }),
    setting({ type = "toggle", key = "questieList", label = "Use Questie's quest list",
      description = "Also marks items you were given or collected for a finished quest, as Questie lists them. "
          .. "Off, only items that start a quest are marked: the game itself says which quest those are for.",
      disabled = function() return not db.questDoneMarks or not bags.HasQuestie() end,
      disabledReason = "Needs Finished quest marks on, and Questie installed." }),
    { type = "header", label = "Junk and sorting" },
    setting({ type = "toggle", key = "autoSellJunk", label = "Sell junk at merchants",
      description = "Poor items and items you marked, one at a time. Items whose quest state is unknown are kept. "
          .. "Drag an item onto the junk button to mark or unmark it.", apply = function() end }),
    { type = "button", label = "Forget junk marks", confirm = true,
      description = "Clears the items you marked as junk and the ones you protected.",
      action = function()
          for key in pairs(db.markedJunk) do db.markedJunk[key] = nil end
          for key in pairs(db.protectedJunk) do db.protectedJunk[key] = nil end
          if bags.active then bags:JunkChanged() end
      end },
    setting({ type = "toggle", key = "reverseSort", label = "Sort right to left", apply = function() end,
      description = "Blizzard's cleanup fills your bags from the last slot instead of the first.",
      disabled = function() return not bags:CanReverseSort() end,
      disabledReason = "This client cannot change the sort direction." }),
    { type = "header", label = "Bank" },
    setting({ type = "toggle", key = "bankView", label = "Bank view",
      description = "Every purchased tab of the bank Blizzard's bank shows, in one AuroUI window beside it, with "
          .. "Deposit and Take for the items your search or tab shows. Buying tabs stays in Blizzard's bank.",
      apply = function() if bags.active then bags:ApplyBank() end end }),
    setting({ type = "toggle", key = "restock", label = "Restock when the bank opens",
      description = "Takes items from the bank until your bags hold the counts on this character's restock "
          .. "list. Set them with /auro bags restock <item> <count>.", apply = function() end }),
    { type = "button", label = "Clear the restock list", confirm = true,
      description = "Forgets this character's restock counts. /auro bags restock list shows them.",
      disabled = function() return bags:RestockCount() == 0 end,
      disabledReason = "the restock list is empty",
      action = function() bags:ClearRestock() end },
    { type = "header", label = "Size and layout" },
    range("slotSize", "Slot size", 1, "The width and height of each item slot."),
    range("spacing", "Spacing", 1, "The gap between slots."),
    range("perRow", "Slots per row", 1, "How many slots each row holds; the window grows to fit."),
    range("fontSize", "Font size", 1, "Stack counts, item levels and marks on the slots."),
}

-- Module ----------------------------------------------------------------------------------------

engine:On("MediaChanged", function()
    if bags.active then bags:Restyle() end
end)
engine:On("LayoutShared", function(name)
    if name == "altInventories" and bags.active then bags:RefreshOthers() end
end)

local function whenShown(fn)
    return function(...)
        if bags.active and bags.window and bags.window:IsShown() then fn(...) end
    end
end

-- Panels Blizzard opens the bags for: show the window too.
local OPENERS = { "MERCHANT_SHOW", "BANKFRAME_OPENED", "MAIL_SHOW", "TRADE_SHOW", "AUCTION_HOUSE_SHOW" }

local function registerEvents()
    handle:RegisterEvent("BAG_UPDATE_DELAYED", function()
        handle:Coalesce("refresh", function()
            if not bags.active then return end
            bags:Refresh()
            if bags.window and bags.window:IsShown() then bags:UpdateFooter() end
        end, 0.05)
    end)
    for _, event in ipairs({ "BAG_CONTAINER_UPDATE", "BAG_SLOT_FLAGS_UPDATED" }) do
        handle:RegisterEvent(event, function()
            if bags.active then bags:Refresh() end
        end)
    end
    handle:RegisterEvent("BAG_UPDATE_COOLDOWN", whenShown(function() bags:UpdateCooldowns() end))
    handle:RegisterEvent("ITEM_LOCK_CHANGED", whenShown(function(_, bag, slot)
        if bag and slot then bags:UpdateBagSlot(bag, slot) end
    end))
    for _, event in ipairs({ "INVENTORY_SEARCH_UPDATE", "BAG_NEW_ITEMS_UPDATED", "QUEST_ACCEPTED",
        "QUEST_REMOVED", "QUEST_TURNED_IN", "UNIT_QUEST_LOG_CHANGED", "EQUIPMENT_SETS_CHANGED" }) do
        handle:RegisterEvent(event, whenShown(function()
            handle:Coalesce("slots", function() if bags.window:IsShown() then bags:UpdateSlots() end end, 0.05)
        end))
    end
    handle:RegisterEvent("GET_ITEM_INFO_RECEIVED", whenShown(function()
        if not bags.itemInfoPending then return end
        bags.itemInfoPending = nil
        handle:Coalesce("slots", function()
            if not bags.window:IsShown() then return end
            -- An item level that just arrived may change the order.
            if db.compact and db.order == "level" then bags:Rebuild() else bags:UpdateSlots() end
            bags:RefreshOthers()
        end, 0.2)
    end))
    handle:RegisterEvent("PLAYER_MONEY", whenShown(function() bags:UpdateMoney() end))
    for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP" }) do
        handle:RegisterEvent(event, function()
            bags.ForgetWorn()
            if bags.active and bags.window and bags.window:IsShown() then
                handle:Coalesce("slots", function() if bags.window:IsShown() then bags:UpdateSlots() end end, 0.05)
            end
        end)
    end
    handle:RegisterEvent("CURSOR_CHANGED", whenShown(function() bags:UpdateHeader() end))
    for _, event in ipairs(OPENERS) do
        handle:RegisterEvent(event, function()
            if event == "MERCHANT_SHOW" then bags.atMerchant = true end
            if event == "BANKFRAME_OPENED" then bags:BankOpened() end
            if not bags.active then return end
            handle:Coalesce("open", function() bags:Open() end, 0)
            if event == "MERCHANT_SHOW" then
                if bags.window then bags:UpdateHeader() end
                if db.autoSellJunk then handle:After(0.3, function() bags:SellJunk(true) end) end
            end
        end)
    end
    handle:RegisterEvent("BANKFRAME_CLOSED", function() bags:BankClosed() end)
    handle:RegisterEvent("MERCHANT_CLOSED", function()
        bags.atMerchant = false
        if bags.active and bags.window then bags:UpdateHeader() end
    end)
    handle:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        if not bags.active or not bags.window then return end
        if bags.rebuildPending then
            if bags.window:IsShown() then
                bags:Restyle()
            else
                bags.stale = true
            end
        end
        bags:PlaceWindow()
        bags:BankAfterCombat()
    end)
end

handle = engine:RegisterModule(addonName, {
    title = "Bags",
    minApi = 1,
    version = 1,
    enabledByDefault = false,
    appearance = true,
    secure = true,
    defaults = defaults,
    charDefaults = { restock = {} },
    category = "Interface",
    command = "bags",
    description = "One window with search, filter tabs, groups, bag roles, upgrade arrows, junk selling, "
        .. "sorting, a bank view and your other characters' bags.",
    settings = settings,
    readability = {
        compact = { slotSize = 32 }, comfortable = { slotSize = 36 },
        summary = { compact = "slots 32", comfortable = "slots 36" },
    },
    conflicts = { "ElvUI", "Bagnon", "AdiBags", "ArkInventory", "BetterBags", "Baganator", "Combuctor", "OneBag3" },
    about = "All your bags in one window with search, tabs, junk selling and sorting. "
        .. "Blizzard's bag frames are hidden while it is on. The bank view and restock are optional; buying bank "
        .. "tabs stays in Blizzard's bank.",
    selfTest = function(add)
        if bags.window then add("pass", "The bag window is built.")
        else add("fail", "The bag window was not built.") end
        if bags.active and bags.window and bags.window:IsShown() and bags.activeTab == "all"
            and #(bags.window.slots or {}) == 0 then
            add("fail", "The bag window is open but shows no slots.")
        end
    end,
    controls = {
        { label = function() return "Open bags" end, action = function() if active() then toggle() end end },
        { label = function() return "Sort" end, action = function() if active() then bags:Sort() end end,
          description = "Blizzard's bag cleanup. Also /auro bags sort." },
    },
    setup = function(saved, store)
        repair(saved)
        repairRestock(store)
        db = saved
        bags.db, bags.handle, bags.store = saved, handle, store
        bags.activeTab = "all"
        engine.Layout:Register(addonName, "window", {
            label = "Bags",
            default = positions,
            get = function() return db.position end,
            size = function()
                local window = bags.window
                if window then
                    return math.max(engine.SafeNumber(window:GetWidth(), 0), 20),
                        math.max(engine.SafeNumber(window:GetHeight(), 0), 20)
                end
                return 380, 300
            end,
            isActive = function() return bags.active == true end,
            isOpen = function() return bags.window ~= nil and bags.window:IsShown() end,
            apply = function() bags:PlaceWindow() end,
        })
    end,
    onEnable = function()
        -- Merchant and bank events are not heard while off.
        bags.atMerchant, bags.bankOpen = false, false
        registerEvents()
        handle:HideBlizzard("containerFrames")
        handle:Publish("bagToggle", toggle)
        bags:Apply(true)
    end,
    onDisable = function()
        bags.atMerchant = false
        bags:HideOthers()
        bags:StopMoves()
        bags:HideBankView()
        bags:Apply(false)
    end,
    onProfile = function(saved)
        repair(saved)
        db = saved
        bags.db = saved
        bags.activeTab = "all"
        if bags.active then
            bags:Apply()
            bags:ApplyBank()
        end
    end,
    onCommand = onCommand,
})

-- The bull on empty slots follows the suite's Appearance.
engine:On("AppearanceChanged", function(owner)
    if owner ~= nil or not bags.active then return end
    bags:UpdateSlots()
end)

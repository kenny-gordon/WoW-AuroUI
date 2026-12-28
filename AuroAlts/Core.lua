-- AuroAlts: keeps the current character's record up to date from game
-- events, captures mail sent to the account's own characters, and wires the
-- launcher, commands, settings and module registration (/auro alts).
-- Data.lua records and reads, List.lua and Window.lua draw the window,
-- Tooltip.lua adds item tooltip lines.
local addonName, alts = ...
local engine = AuroEngine
local Data, Window, Tooltip = alts.Data, alts.Window, alts.Tooltip
local say = alts.Say
local handle

local ICON = "Interface\\Icons\\INV_Misc_Bag_10"

-- Settings follow the profile; records and the minimap button's place are
-- account-wide (store.global), so a profile reset never touches them.
local defaults = {
    tooltipCounts = true, tooltipCrafters = true, tooltipLearners = true, tooltipDetail = "auto",
    tooltipFaction = "all", tooltipInCombat = true, cooldownReminder = true,
}
alts.defaults = defaults

local DETAIL = {
    { value = "auto", label = "Compact above 3 characters" },
    { value = "full", label = "Always full" },
    { value = "compact", label = "Always compact" },
}
local FACTIONS = { { value = "all", label = "All factions" }, { value = "same", label = "Current faction only" } }

local function oneOf(list, value)
    for _, choice in ipairs(list) do
        if choice.value == value then return true end
    end
    return false
end

local function repairSettings(saved)
    local fixed = {}
    for key, value in pairs(defaults) do
        if type(value) == "boolean" and type(saved[key]) ~= "boolean" then
            saved[key] = value
            fixed[#fixed + 1] = key
        end
    end
    if not oneOf(DETAIL, saved.tooltipDetail) then
        saved.tooltipDetail = defaults.tooltipDetail
        fixed[#fixed + 1] = "tooltipDetail"
    end
    if not oneOf(FACTIONS, saved.tooltipFaction) then
        saved.tooltipFaction = defaults.tooltipFaction
        fixed[#fixed + 1] = "tooltipFaction"
    end
    if #fixed > 0 then
        engine.Log:Warn(addonName, "settings.repair", "Restored defaults for damaged settings: "
            .. table.concat(fixed, ", ") .. ".")
    end
    return fixed
end
alts.RepairSettings = repairSettings

local function current()
    local key = alts.CurrentKey()
    return key and alts.data and alts.data.chars[key], key
end

local function changed() Window.RequestRefresh() end

-- Collection -------------------------------------------------------------------------------------

local function collectAll()
    if not alts.active then return end
    local key = alts.CurrentKey()
    if not key then return end
    Data.CollectCharacter(alts.data, key)
    -- Lockouts arrive with UPDATE_INSTANCE_INFO once the server answers.
    Data.Call(rawget(_G, "RequestRaidInfo"))
    changed()
end
alts.CollectAll = collectAll

-- Character data settles a moment after login or a level change.
local function scheduleCollection()
    if handle then handle:Coalesce("collect", collectAll, 2) end
end
alts.ScheduleCollection = scheduleCollection

-- Profession windows fire several list updates while they load; scan once they settle.
local function scheduleProfessionScan()
    handle:Debounce("profession", function()
        if alts.active and Data.ScanOpenProfession(alts.data, alts.CurrentKey()) then changed() end
    end, 0.1)
end

-- Characters -------------------------------------------------------------------------------------

-- A full saved name, or a short name when only one character has it. A
-- name without a realm matches the current realm first.
function alts.FindCharacter(name)
    if type(name) ~= "string" or name == "" or not alts.data then return nil end
    local chars = alts.data.chars
    if chars[name] then return name end
    local realm = (alts.CurrentKey() or ""):match("%-(.+)$")
    if realm and not name:find("-", 1, true) and chars[name .. "-" .. realm] then return name .. "-" .. realm end
    local lower, found = name:lower(), nil
    for key in pairs(chars) do
        if key:lower() == lower or Data.ShortName(key):lower() == lower then
            if found then return nil, true end
            found = key
        end
    end
    return found
end

-- Forgetting the character being played starts its record over, so it keeps being tracked.
function alts.Forget(key)
    if not alts.active then return false end
    if not Data.DeleteCharacter(alts.data, key) then return false end
    if Window.selected == key then Window.selected = "ALL" end
    say("forgot " .. key .. ".")
    if key == alts.CurrentKey() and alts.active then scheduleCollection() end
    Window.Changed()
    return true
end

function alts.ConfirmForget(key)
    if not alts.active then return end
    engine.UI.Confirm("Forget " .. key .. "?", "AuroAlts deletes this character's saved gold, bags, bank, mail, "
        .. "currencies, recipes and lockouts. Logging in on it records it again.", "Forget",
        function() alts.Forget(key) end)
end

function alts.ToggleHidden(key)
    local hidden = not Data.IsHidden(alts.data, key)
    Data.SetHidden(alts.data, key, hidden)
    say(key .. (hidden and " is now hidden from account totals and tooltips." or " is shown again."))
    Window.Changed()
end

-- Mail sent to the account's own characters ---------------------------------------------------

-- Mail goes to the sender's realm unless a realm is given, so a bare name
-- never matches a same-named character elsewhere.
local function mailRecipient(recipient)
    local wanted = recipient:lower()
    local realm = (alts.CurrentKey() or ""):match("%-(.+)$")
    local sameRealm = realm and not recipient:find("-", 1, true) and (wanted .. "-" .. realm:lower())
    for key in pairs(alts.data.chars) do
        local lower = key:lower()
        if lower == wanted or lower == sameRealm then return key end
    end
end

local function readSendMail()
    local items = {}
    for i = 1, tonumber(rawget(_G, "ATTACHMENTS_MAX_SEND")) or 12 do
        local name, itemID, icon, amount, quality = Data.Call(rawget(_G, "GetSendMailItem"), i)
        itemID = engine.SafeNumber(itemID)
        if not itemID and engine.SafeString(name) then
            local link = Data.Call(rawget(_G, "GetSendMailItemLink"), i)
            itemID = not engine.IsSecret(link) and type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
        end
        if itemID then
            items[#items + 1] = { itemID = itemID, name = engine.SafeString(name, "Item " .. itemID),
                count = engine.SafeNumber(amount, 1), icon = engine.SafeNumber(icon, 134400),
                quality = engine.SafeNumber(quality, 1) }
        end
    end
    return items, engine.SafeNumber(Data.Call(rawget(_G, "GetSendMailMoney")), 0)
end

-- SendMail's arguments, before it runs; MAIL_SEND_SUCCESS confirms it.
function alts.CaptureOutgoing(recipient)
    alts.outgoing = nil
    if not alts.active or engine.IsSecret(recipient) or type(recipient) ~= "string" then return end
    local key = mailRecipient(recipient:match("^%s*(.-)%s*$"))
    if not key or key == alts.CurrentKey() then return end
    local items, money = readSendMail()
    if #items > 0 or money > 0 then alts.outgoing = { key = key, items = items, money = money } end
end

-- A secure hook on the global function, as AuroBags hooks the bag functions:
-- installed once, and it does nothing while AuroAlts is off.
local function installMailHook()
    if alts.mailHooked then return end
    local hook = rawget(_G, "hooksecurefunc")
    if type(hook) ~= "function" or type(rawget(_G, "SendMail")) ~= "function" then return end
    alts.mailHooked = pcall(hook, "SendMail", function(recipient) alts.CaptureOutgoing(recipient) end)
end

-- Events -----------------------------------------------------------------------------------------

local function withChar(fn)
    return function(...)
        local char = current()
        if char then fn(char, ...) end
    end
end

local function stamp(char)
    char.gold, char.lastSeen = Data.Gold() or char.gold, time()
end

-- Gold is read once more a moment after a change and after a fight. In a dungeon
-- group the record was once out of date for over a minute; why isn't known, so
-- this covers a late amount and a missed event.
local function recordGold(char)
    stamp(char)
    Data.RecordGold(char)
    changed()
end
local function scheduleGold()
    handle:Debounce("gold", function()
        local char = alts.active and current()
        if char and Data.Gold() ~= char.gold then recordGold(char) end
    end, 1)
end

local handlers = {
    PLAYER_ENTERING_WORLD = scheduleCollection,
    PLAYER_LEVEL_UP = scheduleCollection,
    UPDATE_INSTANCE_INFO = withChar(function(char)
        if Data.CollectLockouts(char) then changed() end
    end),
    BOSS_KILL = function() Data.Call(rawget(_G, "RequestRaidInfo")) end,
    SKILL_LINES_CHANGED = withChar(function(char)
        Data.CollectProfessions(char)
        changed()
    end),
    PLAYER_MONEY = withChar(function(char)
        recordGold(char)
        scheduleGold()
    end),
    PLAYER_REGEN_ENABLED = withChar(scheduleGold),
    BAG_UPDATE_DELAYED = withChar(function(char)
        Data.CollectBags(char)
        if alts.bankOpen then Data.CollectBank(char) end
        stamp(char)
        changed()
    end),
    PLAYER_EQUIPMENT_CHANGED = withChar(function(char)
        Data.CollectEquipped(char)
        changed()
    end),
    BANKFRAME_OPENED = function()
        alts.bankOpen = true
        local char = current()
        if not char then return end
        Data.CollectBank(char)
        char.lastSeen = time()
        changed()
    end,
    PLAYERBANKSLOTS_CHANGED = withChar(function(char)
        if alts.bankOpen and Data.CollectBank(char) then changed() end
    end),
    BANKFRAME_CLOSED = function() alts.bankOpen = nil end,
    MAIL_SHOW = function() alts.mailOpen = true end,
    MAIL_INBOX_UPDATE = withChar(function(char)
        if alts.mailOpen and Data.CollectMail(char) then changed() end
    end),
    -- Not read again on closing: the inbox may already be cleared then.
    MAIL_CLOSED = function() alts.mailOpen = nil end,
    MAIL_SEND_SUCCESS = function()
        local sent = alts.outgoing
        alts.outgoing = nil
        if sent and Data.AddMail(alts.data, sent.key, sent.items, sent.money) then changed() end
    end,
    MAIL_FAILED = function() alts.outgoing = nil end,
    CURRENCY_DISPLAY_UPDATE = withChar(function(char)
        if Data.CollectCurrencies(char) then changed() end
    end),
    ITEM_DATA_LOAD_RESULT = function(itemID, success)
        if rawequal(success, true) and not engine.IsSecret(itemID) and Data.BackfillItem(alts.data, itemID) then
            changed()
        end
    end,
    -- Forever clears money and experience before PLAYER_LOGOUT, so reading
    -- them here saved zeros. They are current from their own events: only
    -- the time is stamped, from which offline rest is estimated.
    PLAYER_LOGOUT = withChar(function(char)
        local now = time()
        char.lastSeen, char.restSeen = now, now
    end),
    MODIFIER_STATE_CHANGED = function(key) Tooltip.OnModifier(key) end,
}
local function updateXP(char)
    Data.CollectXP(char)
    changed()
end
for _, event in ipairs({ "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_UPDATE_RESTING" }) do
    handlers[event] = withChar(updateXP)
end
local function updateLocation(char)
    Data.CollectLocation(char)
    changed()
end
for _, event in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "HEARTHSTONE_BOUND" }) do
    handlers[event] = withChar(updateLocation)
end
for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED" }) do
    handlers[event] = scheduleProfessionScan
end
alts.handlers = handlers

local function registerEvents()
    for event, fn in pairs(handlers) do
        -- Events this client does not have are skipped.
        handle:RegisterEvent(event, function(_, ...) fn(...) end)
    end
end

-- Launcher ---------------------------------------------------------------------------------------

local function describe(tooltip)
    if not (tooltip and tooltip.AddLine) then return end
    local colors = engine.Skin.colors
    local accent, muted = colors.accent, colors.muted
    tooltip:AddLine("AuroAlts", accent[1], accent[2], accent[3])
    if not alts.active then
        tooltip:AddLine("Off: turn it on in AuroUI settings.", muted[1], muted[2], muted[3])
    elseif alts.data then
        local total = 0
        for _ in pairs(alts.data.chars) do total = total + 1 end
        tooltip:AddDoubleLine("Characters", tostring(total), 0.8, 0.8, 0.8, 1, 1, 1)
        tooltip:AddDoubleLine("Account gold", Data.Money(Data.TotalGold(alts.data)), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    tooltip:AddLine("Left-click: open your characters", muted[1], muted[2], muted[3])
    tooltip:AddLine("Right-click: AuroUI settings", muted[1], muted[2], muted[3])
end

local function onLauncherClick(_, button)
    if button == "RightButton" then
        engine:ToggleOptions(true)
    elseif alts.active then
        Window.Toggle()
    else
        say("turn AuroAlts on first (/auro alts enable).")
    end
end

local function minimapSaved() return alts.data and alts.data.minimap end

local function showLauncher()
    local saved = minimapSaved()
    if not saved then return end
    if not alts.launcher then
        alts.launcher = engine.Launcher:RegisterModuleButton(addonName, "AuroAlts", {
            icon = ICON, label = "AuroAlts", OnClick = onLauncherClick, OnTooltipShow = describe,
        }, saved)
    end
    engine.Launcher:ShowModuleButton("AuroAlts", alts.active == true and not saved.hide)
end
alts.ShowLauncher = showLauncher

function alts.SetMinimapShown(show)
    local saved = minimapSaved()
    if not saved then return end
    saved.hide = not show
    showLauncher()
end

function alts.MinimapShown()
    local saved = minimapSaved()
    return saved ~= nil and not saved.hide
end

-- Commands ---------------------------------------------------------------------------------------

local function active()
    if alts.active then return true end
    say("turn AuroAlts on first (/auro alts enable).")
    return false
end

local function trim(text) return (text or ""):match("^%s*(.-)%s*$") end

local function withCharacter(argument, fn)
    local name = trim(argument)
    local key, ambiguous = alts.FindCharacter(name)
    if key then return fn(key) end
    if ambiguous then
        say("more than one character is called " .. name .. "; use the full name shown in the window.")
    else
        say("no character called " .. (name ~= "" and name or "that") .. " (use the name shown in the window).")
    end
end

local function goldCommand()
    for _, entry in ipairs(Data.Characters(alts.data, "gold")) do
        say(Data.ColoredName(entry.key, entry.data.class, true) .. ": " .. Data.Money(entry.data.gold) .. "  "
            .. Data.MoneyDelta(Data.GoldDelta(entry.data, 7)) .. " this week")
    end
    local mail = Data.MailGold(alts.data)
    say("account total: " .. Data.Money(Data.TotalGold(alts.data))
        .. (mail > 0 and ("  (+" .. Data.Money(mail) .. " in mail)") or ""))
end

local function findCommand(argument)
    local text = trim(argument)
    if text == "" then return say("use /auro alts find <item name>.") end
    local items = Data.Items(Data.Characters(alts.data, "name"), text:lower(), { key = "total", desc = true })
    if #items == 0 then return say("no recorded items match " .. text .. ".") end
    for i = 1, math.min(5, #items) do
        local item, holders = items[i], {}
        for _, owner in ipairs(item.breakdown or {}) do
            holders[#holders + 1] = Data.ColoredName(owner.key, owner.class) .. " " .. owner.amount
        end
        say(item.name .. " x" .. item.total .. ": " .. table.concat(holders, ", "))
    end
    if #items > 5 then say((#items - 5) .. " more; open the window (/auro alts) to see them all.") end
end

local function onCommand(rest)
    local command, argument = (rest or ""):match("^(%S*)%s*(.-)%s*$")
    command = (command or ""):lower()
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
    elseif command == "" or command == "show" then
        if active() then Window.Toggle() end
    elseif command == "recipes" or command == "lockouts" or command == "cooldowns" then
        if active() then Window.ShowTab(command) end
    elseif command == "gold" then
        if active() then goldCommand() end
    elseif command == "find" then
        if active() then findCommand(argument) end
    elseif command == "hide" then
        if active() then withCharacter(argument, alts.ToggleHidden) end
    elseif command == "delete" then
        if active() then withCharacter(argument, alts.ConfirmForget) end
    elseif command == "export" then
        if active() then alts.Share.ShowExport() end
    elseif command == "import" then
        if active() then alts.Share.ShowImport() end
    elseif command == "minimap" then
        alts.SetMinimapShown(not alts.MinimapShown())
        say("minimap button " .. (alts.MinimapShown() and "shown." or "hidden."))
    else
        say("use /auro alts [show], recipes, lockouts, cooldowns, gold, find <item>, hide <name>, delete <name>, export, "
            .. "import, minimap, enable or disable.")
    end
end
alts.OnCommand = onCommand

-- Settings ---------------------------------------------------------------------------------------

local settings = {
    { type = "header", label = "General" },
    { type = "toggle", label = "Show minimap button",
      description = "Opens the window; right-click it for these settings. Broker displays list AuroAlts either way. "
          .. "Shared by every character.",
      get = function() return alts.MinimapShown() end, set = function(value) alts.SetMinimapShown(value) end },
    { type = "button", label = "Hide or forget a character",
      description = "Select it in the window: its banner has Hide (out of totals and tooltips) and Forget. "
          .. "Also /auro alts hide <name> and /auro alts delete <name>.",
      action = function() if active() then Window.Show() end end },
    { type = "header", label = "Another computer" },
    { type = "button", label = "Export characters",
      description = "Every recorded character as one string to copy. Paste it into Import on your other computer, "
          .. "or keep it in a text file as a backup. Also /auro alts export.",
      action = function() if active() then alts.Share.ShowExport() end end },
    { type = "button", label = "Import characters",
      description = "Paste a string from Export. New characters are added and ones played more recently on the "
          .. "other computer are brought up to date; nothing is removed. Also /auro alts import.",
      action = function() if active() then alts.Share.ShowImport() end end },
    { type = "header", label = "Item tooltips" },
    { type = "toggle", key = "tooltipCounts", label = "Counts on your characters",
      description = "How many of an item each character holds in bags, bank, worn gear and mail." },
    { type = "toggle", key = "tooltipCrafters", label = "Who can craft it",
      description = "The characters whose recorded recipes make the item, and whether the account has the materials." },
    { type = "toggle", key = "tooltipLearners", label = "Who can learn a recipe",
      description = "On recipe items, each character with that profession: can learn now, needs more skill, "
          .. "or already knows it." },
    { type = "select", key = "tooltipDetail", label = "Detail", choices = DETAIL,
      description = "Full lists every character; compact is a one-line summary. Hold Shift for the full list either way." },
    { type = "select", key = "tooltipFaction", label = "Characters in tooltips", choices = FACTIONS,
      description = "Mail does not cross factions; limit tooltips to the characters you can mail." },
    { type = "toggle", key = "tooltipInCombat", label = "Show in combat",
      description = "Off keeps item tooltips short during combat; the lines come back as it ends." },
    { type = "header", label = "Cooldowns" },
    { type = "toggle", key = "cooldownReminder", label = "Say when cooldowns are ready",
      description = "At login, one chat line names the profession cooldowns on any character that came ready since. "
          .. "The Cooldowns tab (/auro alts cooldowns) lists them all." },
}

-- Module -----------------------------------------------------------------------------------------

local function apply(on)
    alts.active = on and true or false
    if not alts.active then
        alts.bankOpen, alts.mailOpen, alts.outgoing = nil, nil, nil
        Window.Hide()
    end
    showLauncher()
end

local function counts(items)
    local result = {}
    for itemID, value in pairs(items or {}) do result[itemID] = Data.Count(value) end
    return result
end

local function openInventory(key, text, where)
    if alts.active then Window.ShowInventory(key, text, where) end
end

-- Other modules' read-only view of the account's characters: the characters
-- not hidden, other than the one played, each with name, class, level, when
-- it was seen and its bags, bank, worn gear and mail as itemID -> count; an
-- item lookup (name, icon, quality); and a function that opens AuroAlts'
-- Inventory tab on a character, a search and a place.
function alts.Inventories()
    local data, current = alts.data, alts.CurrentKey()
    local list = {}
    for key, char in pairs(data and data.chars or {}) do
        if key ~= current and not Data.IsHidden(data, key) then
            list[#list + 1] = { key = key, name = Data.ShortName(key), class = char.class, level = char.level,
                seen = char.lastSeen, bankSeen = char.bankSeen, mailSeen = char.mailSeen, bags = counts(char.bags), bank = counts(char.bank),
                equipped = counts(char.equipped), mail = counts(char.mail) }
        end
    end
    table.sort(list, function(a, b) return a.key < b.key end)
    return list, Data.ItemMeta, openInventory
end

handle = engine:RegisterModule(addonName, {
    title = "Alts",
    minApi = 1,
    version = 1,
    enabledByDefault = false,
    appearance = true,
    defaults = defaults,
    globalDefaults = {},
    category = "Tools",
    command = "alts",
    description = "Gold, items, mail, professions and lockouts across your characters, and who can craft what.",
    settings = settings,
    conflicts = { "Altoholic", "DataStore" },
    about = "Records each character you play while it is on: gold, bags, bank, mail, currencies, "
        .. "professions and lockouts. Open its bank, mailbox and each profession window once to record those too.",
    selfTest = function(add)
        if not alts.db then return add("fail", "Settings did not load.") end
        if alts.mailHooked then add("pass", "Sent mail is recorded.")
        else add("warn", "Sent mail is not recorded: the client has no SendMail to hook.") end
        local char, gold = current(), Data.Gold()
        if not char then add("warn", "This character is not recorded yet.")
        elseif gold and char.gold ~= gold then add("fail", "This character's recorded gold is out of date.")
        else add("pass", "This character is recorded.") end
    end,
    controls = {
        { label = function() return "Open window" end, action = function() if active() then Window.Show() end end,
          description = "Also /auro alts, or click the minimap button." },
        { label = function() return "Recipe items" end, action = function() if active() then Window.ShowTab("recipes") end end },
    },
    setup = function(saved, store)
        repairSettings(saved)
        Data.Repair(store.global)
        alts.db, alts.data, alts.handle = saved, store.global, handle
        Window.Restore()
        Tooltip.Install()
        installMailHook()
    end,
    onEnable = function()
        apply(true)
        registerEvents()
        -- AuroBags' view of other characters' bags and bank reads through this.
        handle:Publish("altInventories", alts.Inventories)
        -- Turning it on records the character being played.
        scheduleCollection()
        handle:After(15, alts.CooldownReminder)
    end,
    onDisable = function() apply(false) end,
    onProfile = function(saved)
        repairSettings(saved)
        alts.db = saved
        Window.Changed()
    end,
    onCommand = onCommand,
})
alts.module = handle

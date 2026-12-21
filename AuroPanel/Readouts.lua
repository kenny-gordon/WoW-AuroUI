-- AuroPanel readouts (PNL-02, PNL-05), modelled on Titan Panel plugins and ElvUI data texts:
-- each has a short value, a tooltip with details and a click.
--
-- A readout: id, label, desc, get() -> text[, color], tooltip(add),
-- events, periodic (refreshed once a second), supported(), hint,
-- click(widget, button), rightClick, onEnter, bare (no label).
-- A readout that fails shows "Unavailable" and reports once (Bar.lua).
local _, panel = ...
local engine = AuroEngine
local SafeNumber, SafeString, IsSecret = engine.SafeNumber, engine.SafeString, engine.IsSecret

local GREEN, YELLOW, RED, GREY = { 0.3, 0.9, 0.3 }, { 1, 0.82, 0.2 }, { 1, 0.3, 0.25 }, { 0.6, 0.6, 0.6 }
panel.GREEN, panel.YELLOW, panel.RED, panel.GREY = GREEN, YELLOW, RED, GREY

-- A readable, finite number, or an error the readout reports.
local function number(value)
    local n = SafeNumber(value)
    assert(n ~= nil and n == n and n ~= math.huge and n ~= -math.huge, "The client did not give a readable number.")
    return n
end
panel.Number = number

local function threshold(value, good, warn, higherIsBetter)
    if higherIsBetter then return value >= good and GREEN or value >= warn and YELLOW or RED end
    return value <= good and GREEN or value <= warn and YELLOW or RED
end
panel.Threshold = threshold

local function call(fn, ...)
    if type(fn) == "function" then return pcall(fn, ...) end
    return false
end

local function say(text) print("AuroPanel: " .. text) end
panel.Say = say

-- Whether every dotted name exists.
local function has(...)
    for _, name in ipairs({ ... }) do
        local value = _G
        for part in name:gmatch("[^%.]+") do value = type(value) == "table" and value[part] or nil end
        if value == nil then return false end
    end
    return true
end
panel.Has = has

-- A click that opens one of Blizzard's windows: the first toggle that exists.
-- Not in combat: an addon opening Blizzard's panels then can taint their
-- layout. ElvUI's data texts refuse the same windows; the
-- player's own key bindings still open them.
local function toggle(...)
    local names = { ... }
    return function()
        if InCombatLockdown() then return say("open that window after combat, or use its key binding.") end
        for _, entry in ipairs(names) do
            local name, arg = entry, nil
            if type(entry) == "table" then name, arg = entry[1], entry[2] end
            local fn = _G[name]
            if type(fn) == "function" then
                local ok, failure = pcall(fn, arg)
                if ok then return end
                return say(name .. " failed: " .. SafeString(failure, "restricted error"))
            end
        end
        say("that window is not available on this client.")
    end
end
panel.Toggle = toggle

-- A bag module's own toggle when one is on (AuroBags publishes bagToggle),
-- else Blizzard's.
local function toggleBags()
    local own = engine.Layout:GetShared("bagToggle")
    if type(own) == "function" then
        own()
        return
    end
    for _, name in ipairs({ "ToggleAllBags", "OpenAllBags" }) do
        if type(_G[name]) == "function" then
            pcall(_G[name])
            return
        end
    end
    say("the bag toggle is not available on this client.")
end

-- Gold ------------------------------------------------------------------------------------------
-- Every character's gold, account-wide (the module's global store, ENG-29).

local function formatMoney(copper)
    copper = math.floor(math.abs(copper))
    return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end
panel.FormatMoney = formatMoney

function panel:TrackGold()
    if not self.store or type(GetMoney) ~= "function" then return end
    local ok, copper = pcall(function() return number(GetMoney()) end)
    if not ok or copper < 0 then return end
    self.sessionStart = self.sessionStart or copper
    local key = self.store.keys and self.store.keys.char or "Character"
    local _, class = UnitClass("player")
    self.store.global.gold[key] = { copper = copper, class = SafeString(class) }
end

local function money()
    assert(type(GetMoney) == "function", "GetMoney is not available.")
    local copper = number(GetMoney())
    panel:TrackGold()
    return formatMoney(copper)
end

local function classText(class, text)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if type(color) ~= "table" or type(color.r) ~= "number" then return text end
    return string.format("|cff%02x%02x%02x%s|r", math.floor(color.r * 255 + 0.5), math.floor(color.g * 255 + 0.5),
        math.floor(color.b * 255 + 0.5), text)
end
panel.ClassText = classText

local function moneyTooltip(add)
    local copper = number(GetMoney())
    local change = copper - (panel.sessionStart or copper)
    add("Session", (change < 0 and "-" or "+") .. formatMoney(change), change < 0 and RED or GREEN)
    local gold, names, total = panel.store.global.gold, {}, 0
    for name in pairs(gold) do names[#names + 1] = name end
    table.sort(names)
    add(" ")
    for _, name in ipairs(names) do
        local entry = gold[name]
        local amount = type(entry) == "table" and SafeNumber(entry.copper) or nil
        if amount and amount >= 0 then
            total = total + amount
            add(classText(entry.class, name), formatMoney(amount))
        end
    end
    add("Total", formatMoney(total), GREEN)
end

-- Bags ------------------------------------------------------------------------------------------

local function bagCounts()
    assert(C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumFreeSlots,
        "The container API is not available.")
    local count = SafeNumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or SafeNumber(NUM_BAG_SLOTS) or 4
    local list, free, total, generalFree, generalTotal = {}, 0, 0, 0, 0
    for bag = 0, count do
        local size = number(C_Container.GetContainerNumSlots(bag))
        if size > 0 then
            local open, family = C_Container.GetContainerNumFreeSlots(bag)
            open, family = number(open), number(family or 0)
            free, total = free + open, total + size
            if family == 0 then generalFree, generalTotal = generalFree + open, generalTotal + size end
            list[#list + 1] = { bag = bag, free = open, size = size, specialty = family ~= 0 }
        end
    end
    return free, total, list, generalFree, generalTotal
end

-- Warnings use general-purpose slots: a full quiver is not a full bag.
local function bags()
    local free, total, _, generalFree, generalTotal = bagCounts()
    return string.format("%d free / %d", free, total),
        generalTotal > 0 and threshold(generalFree / generalTotal, 0.25, 0.1, true) or nil
end

local function bagsTooltip(add)
    local _, _, list, generalFree, generalTotal = bagCounts()
    add("General-purpose", string.format("%d free / %d", generalFree, generalTotal))
    for _, info in ipairs(list) do
        local name = info.bag == 0 and "Backpack" or ("Bag " .. info.bag)
        if info.specialty then name = name .. " (specialty)" end
        add(name, string.format("%d / %d", info.free, info.size))
    end
end

-- Durability ------------------------------------------------------------------------------------

local SLOTS = {
    { 1, "Head" }, { 3, "Shoulder" }, { 5, "Chest" }, { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" },
    { 9, "Wrist" }, { 10, "Hands" }, { 16, "Main hand" }, { 17, "Off hand" }, { 18, "Ranged" },
}

local function slotDurability(slot)
    local current, maximum = GetInventoryItemDurability(slot)
    if IsSecret(maximum) or maximum ~= nil then
        current, maximum = number(current), number(maximum)
        if maximum > 0 then return math.floor(current * 100 / maximum) end
    end
end

local function durability()
    assert(type(GetInventoryItemDurability) == "function", "The durability API is not available.")
    local lowest
    for slot = 1, 19 do
        local percent = slotDurability(slot)
        if percent then lowest = lowest and math.min(lowest, percent) or percent end
    end
    if not lowest then return "No durable gear" end
    return lowest .. "%", threshold(lowest, 50, 25, true)
end

local function durabilityTooltip(add)
    for _, info in ipairs(SLOTS) do
        local percent = slotDurability(info[1])
        if percent then add(info[2], percent .. "%", threshold(percent, 50, 25, true)) end
    end
end

-- Ammo and soul shards --------------------------------------------------------------------------

local AMMO_SLOT = SafeNumber(INVSLOT_AMMO) or 0
local SOUL_SHARD = 6265
local PROJECTILE = (Enum and Enum.ItemClass and Enum.ItemClass.Projectile) or 6

local function playerClass()
    local _, class = UnitClass("player")
    return SafeString(class)
end

-- Slot 0 is not reliably the ammo slot (a druid with no ammo reports an item
-- there): only a projectile counts.
local function ammoEquipped()
    if type(GetInventoryItemID) ~= "function" then return false end
    local id = GetInventoryItemID("player", AMMO_SLOT)
    if id == nil or IsSecret(id) then return false end
    local instant = C_Item and C_Item.GetItemInfoInstant
    if type(instant) ~= "function" then return false end
    local ok, _, _, _, _, _, classID = pcall(instant, id)
    return ok and classID == PROJECTILE
end

local function ammoCount()
    assert(type(GetInventoryItemCount) == "function", "The inventory count API is not available.")
    if not ammoEquipped() then return 0 end
    return number(GetInventoryItemCount("player", AMMO_SLOT))
end

local function ammo()
    local count = ammoCount()
    if count == 0 then return "No ammo", RED end
    return tostring(count), threshold(count, 200, 50, true)
end

local function ammoTooltip(add)
    local link = type(GetInventoryItemLink) == "function" and GetInventoryItemLink("player", AMMO_SLOT)
    local name = type(link) == "string" and not IsSecret(link) and link:match("%[(.-)%]")
    add(name or "Ammo slot", name and tostring(ammoCount()) or "Empty")
end

local function shardCount()
    local getCount = C_Item and C_Item.GetItemCount
    assert(type(getCount) == "function", "The item count API is not available.")
    return number(getCount(SOUL_SHARD))
end

local function shards()
    local count = shardCount()
    return tostring(count), threshold(count, 5, 2, true)
end

-- Performance -----------------------------------------------------------------------------------

local function latency()
    local _, _, home, world = GetNetStats()
    if not IsSecret(world) and world == nil then world = home end
    return number(home), number(world)
end

local function performance()
    assert(type(GetFramerate) == "function" and type(GetNetStats) == "function", "The performance API is not available.")
    local _, world = latency()
    local fps, ms = math.floor(number(GetFramerate()) + 0.5), math.floor(world + 0.5)
    local fpsColor, msColor = threshold(fps, 45, 25, true), threshold(ms, 100, 250)
    local worst = (fpsColor == RED or msColor == RED) and RED
        or (fpsColor == YELLOW or msColor == YELLOW) and YELLOW or GREEN
    return string.format("%d fps / %d ms", fps, ms), worst
end

local function memory()
    local ok, kb = call(collectgarbage, "count")
    return ok and type(kb) == "number" and kb or nil
end

local function performanceTooltip(add)
    local home, world = latency()
    add("Home latency", string.format("%d ms", home), threshold(home, 100, 250))
    add("World latency", string.format("%d ms", world), threshold(world, 100, 250))
    local fps = math.floor(number(GetFramerate()) + 0.5)
    add("Frame rate", fps .. " fps", threshold(fps, 45, 25, true))
    local kb = memory()
    if kb then add("Addon memory", string.format("%.1f MB", kb / 1024)) end
end

local function collect()
    if InCombatLockdown() then return say("memory is freed out of combat only.") end
    local before = memory()
    if not before or not call(collectgarbage, "collect") then return say("addon memory is not available.") end
    local after = memory() or before
    say(string.format("freed %.1f MB of addon memory.", math.max(0, before - after) / 1024))
end

-- Time ------------------------------------------------------------------------------------------

local function formatTime(hours, minutes)
    if panel.db and panel.db.clock24 == false then
        local suffix = hours >= 12 and "PM" or "AM"
        hours = hours % 12
        return string.format("%d:%02d %s", hours == 0 and 12 or hours, minutes, suffix)
    end
    return string.format("%02d:%02d", hours, minutes)
end
panel.FormatTime = formatTime

local function realmTime()
    assert(type(GetGameTime) == "function", "The realm clock is not available.")
    local hours, minutes = GetGameTime()
    return formatTime(number(hours), number(minutes))
end

local function localTime()
    if type(date) ~= "function" then return nil end
    local ok, hours, minutes = pcall(function() return tonumber(date("%H")), tonumber(date("%M")) end)
    if ok and hours and minutes then return formatTime(hours, minutes) end
end

local function clock()
    if panel.db and panel.db.clockSource == "local" then
        local text = localTime()
        if text then return text end
    end
    return realmTime()
end

local function clockTooltip(add)
    local here = localTime()
    if here then add("Local time", here) end
    add("Realm time", realmTime())
end

-- Zone ------------------------------------------------------------------------------------------

local PVP = { sanctuary = { 0.41, 0.8, 0.94 }, friendly = GREEN, hostile = RED, contested = { 1, 0.6, 0.2 },
    combat = RED, arena = RED }

-- While the world loads the client can give an empty zone name. An empty
-- string is truthy, so each name is checked on its own; with neither, the last
-- name read stays until the next zone event (an empty readout is a failure).
local lastZone
local function location()
    local zone = type(GetMinimapZoneText) == "function" and SafeString(GetMinimapZoneText()) or nil
    zone = zone or (type(GetZoneText) == "function" and SafeString(GetZoneText()) or nil)
    zone = zone or lastZone or "..."
    if zone ~= "..." then lastZone = zone end
    local zonePvP = C_PvP and C_PvP.GetZonePVPInfo
    local okPvP, pvp = call(zonePvP)
    pvp = okPvP and SafeString(pvp) or nil
    return zone, PVP[pvp or ""] or YELLOW
end

local function locationTooltip(add)
    if type(GetZoneText) == "function" then add("Zone", SafeString(GetZoneText(), "")) end
    local sub = type(GetSubZoneText) == "function" and SafeString(GetSubZoneText()) or nil
    if sub and sub ~= "" then add("Subzone", sub) end
    local ok, mapID = call(C_Map and C_Map.GetBestMapForUnit, "player")
    if ok and SafeNumber(mapID) then
        local okPosition, position = call(C_Map.GetPlayerMapPosition, mapID, "player")
        if okPosition and type(position) == "table" and position.GetXY then
            local x, y = position:GetXY()
            x, y = SafeNumber(x), SafeNumber(y)
            if x and y then add("Coordinates", string.format("%.1f, %.1f", x * 100, y * 100)) end
        end
    end
end

-- Friends and guild -----------------------------------------------------------------------------

-- A class token from a token or a localized class name.
local function classToken(text)
    text = SafeString(text, "")
    local upper = text:upper():gsub("%s+", "")
    if RAID_CLASS_COLORS and RAID_CLASS_COLORS[upper] then return upper end
    for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
        for class, name in pairs(names) do
            if name == text then return class end
        end
    end
end

local function friendCounts()
    local online = number(C_FriendList.GetNumOnlineFriends())
    local bnet = 0
    if type(BNGetNumFriends) == "function" then
        local _, count = BNGetNumFriends()
        bnet = SafeNumber(count, 0)
    end
    return online, bnet
end

local function friends()
    local online, bnet = friendCounts()
    online = online + bnet
    return online .. " online", online > 0 and GREEN or GREY
end

local MAX_NAMES = 25

local function friendsTooltip(add)
    local online, bnet = friendCounts()
    local shown = 0
    for i = 1, number(C_FriendList.GetNumFriends()) do
        local info = C_FriendList.GetFriendInfoByIndex(i)
        if type(info) == "table" and info.connected == true and SafeString(info.name) then
            if shown < MAX_NAMES then
                add(classText(classToken(info.className), info.name), SafeString(info.area, ""))
            end
            shown = shown + 1
        end
    end
    if bnet > 0 then add("Battle.net", bnet .. " online", GREEN) end
    if shown > MAX_NAMES then add("More online", tostring(shown - MAX_NAMES), GREY) end
    if shown == 0 and online == 0 and bnet == 0 then add("No friends online", nil, GREY) end
end

-- The message of the day is blocked for addons in combat: read it out of
-- combat and keep the last value (as ElvUI's guild data text does).
local function guildMessage()
    if not InCombatLockdown() then
        local read = (C_GuildInfo and C_GuildInfo.GetMOTD) or rawget(_G, "GetGuildRosterMOTD")
        local ok, text = call(read)
        if ok then panel.guildMessage = SafeString(text) end
    end
    return panel.guildMessage
end

local function guild()
    if not IsInGuild() then return "No guild", GREY end
    guildMessage()
    local _, online = GetNumGuildMembers()
    return number(online) .. " online", GREEN
end

local function guildTooltip(add)
    if not IsInGuild() then return add("Not in a guild", nil, GREY) end
    local name = SafeString(GetGuildInfo("player"))
    if name then add(name, nil, GREEN) end
    local message = guildMessage()
    if message and message ~= "" then add(message, nil, GREY) end
    local shown = 0
    for i = 1, number((GetNumGuildMembers())) do
        local member, _, _, level, _, zone, _, _, online, _, class = GetGuildRosterInfo(i)
        member = SafeString(member)
        if online == true and member then
            if shown < MAX_NAMES then
                local short = member:match("^[^%-]+") or member
                add(classText(SafeString(class), short .. " (" .. tostring(SafeNumber(level) or "?") .. ")"),
                    SafeString(zone, ""))
            end
            shown = shown + 1
        end
    end
    if shown > MAX_NAMES then add("More online", tostring(shown - MAX_NAMES), GREY) end
end

-- The roster is asked for at most every 15 seconds, on hover.
local function requestGuild()
    if type(IsInGuild) ~= "function" or not IsInGuild() then return end
    local now = GetTime()
    if panel.guildAsked and now - panel.guildAsked < 15 then return end
    panel.guildAsked = now
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
    elseif type(GuildRoster) == "function" then GuildRoster() end
end

-- Experience ------------------------------------------------------------------------------------

local RESTED = { 0.35, 0.6, 1 }

local function experience()
    local data = engine.Progress:XP()
    if not data then return engine.Progress:AtMaxLevel() and "Max level" or "Off", GREY end
    local text = string.format("%.1f%%", data.current * 100 / data.max)
    if data.rested > 0 then text = text .. string.format(" (+%d%%)", math.floor(data.rested * 100 / data.max)) end
    return text, data.rested > 0 and RESTED or nil
end

local function experienceTooltip(add)
    add("Level", tostring(engine.Progress:Level()))
    local data = engine.Progress:XP()
    if not data then return end
    add("Experience", engine.Progress:Format(data, "value"))
    add("Remaining", engine.Progress:Format(data, "remaining"))
    if data.rested > 0 then add("Rested", engine.Progress:Number(data.rested), RESTED) end
    if data.quest > 0 then add("Quests to hand in", engine.Progress:Number(data.quest), { 1, 0.75, 0.2 }) end
end

-- The list --------------------------------------------------------------------------------------

panel.readouts = {
    { id = "location", label = "Zone", get = location, tooltip = locationTooltip,
      events = { "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" },
      supported = function() return has("GetMinimapZoneText") or has("GetZoneText") end,
      desc = "The zone, colored by PvP status.", hint = "Click: world map", click = toggle("ToggleWorldMap") },
    { id = "xp", label = "XP", get = experience, tooltip = experienceTooltip,
      events = { "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION" },
      supported = function() return has("UnitXP", "UnitXPMax") end,
      desc = "Experience toward the next level, with the rested bonus." },
    { id = "friends", label = "Friends", get = friends, tooltip = friendsTooltip,
      events = { "FRIENDLIST_UPDATE", "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE", "BN_FRIEND_INFO_CHANGED" },
      supported = function() return has("C_FriendList.GetNumOnlineFriends", "C_FriendList.GetNumFriends") end,
      desc = "Friends online.", hint = "Click: friends list", click = toggle({ "ToggleFriendsFrame", 1 }) },
    { id = "guild", label = "Guild", get = guild, tooltip = guildTooltip, onEnter = requestGuild,
      events = { "GUILD_ROSTER_UPDATE", "GUILD_MOTD", "PLAYER_GUILD_UPDATE" },
      supported = function() return has("IsInGuild", "GetNumGuildMembers", "GetGuildRosterInfo") end,
      desc = "Guild members online.", hint = "Click: guild window",
      click = toggle("ToggleGuildFrame", { "ToggleFriendsFrame", 3 }) },
    { id = "gold", label = "Gold", get = money, tooltip = moneyTooltip, events = { "PLAYER_MONEY" },
      supported = function() return has("GetMoney") end,
      desc = "Money on this character, this session's change and your other characters' gold." },
    { id = "bags", label = "Bags", get = bags, tooltip = bagsTooltip, events = { "BAG_UPDATE_DELAYED" },
      supported = function() return has("C_Container.GetContainerNumSlots") end,
      desc = "Free bag slots. Warnings count general-purpose slots only.", hint = "Click: open bags",
      requested = function() return panel:MenusInPanel() end,
      requestedReason = function() return "Shown because Micro menu and bags in the panel is on." end,
      click = toggleBags },
    { id = "durability", label = "Durability", get = durability, tooltip = durabilityTooltip,
      events = { "UPDATE_INVENTORY_DURABILITY", "PLAYER_EQUIPMENT_CHANGED" },
      supported = function() return has("GetInventoryItemDurability") end,
      desc = "The lowest durability among equipped items.", hint = "Click: character window",
      click = toggle({ "ToggleCharacter", "PaperDollFrame" }) },
    { id = "ammo", label = "Ammo", get = ammo, tooltip = ammoTooltip,
      events = { "UNIT_INVENTORY_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED" },
      supported = function() return has("GetInventoryItemCount") and (playerClass() == "HUNTER" or ammoEquipped()) end,
      desc = "Arrows or bullets in the ammo slot. For hunters, or whenever ammo is equipped.",
      hint = "Click: character window", click = toggle({ "ToggleCharacter", "PaperDollFrame" }) },
    { id = "shards", label = "Soul shards", get = shards,
      tooltip = function(add) add("Soul shards in bags", tostring(shardCount())) end, events = { "BAG_UPDATE_DELAYED" },
      supported = function() return playerClass() == "WARLOCK" and has("C_Item.GetItemCount") end,
      desc = "Soul shards in your bags. Warlocks only.", hint = "Click: open bags", click = toggleBags },
    { id = "performance", label = "Performance", get = performance, tooltip = performanceTooltip, periodic = true,
      supported = function() return has("GetFramerate", "GetNetStats") end,
      desc = "Frame rate and world latency.", hint = "Click: free addon memory", click = collect },
    { id = "clock", label = "Time", get = clock, tooltip = clockTooltip, periodic = true,
      desc = "Local or realm time.", hint = "Click: calendar. Right-click: stopwatch and alarm",
      click = toggle("ToggleCalendar"), rightClick = toggle("TimeManager_Toggle", "ToggleTimeManager") },
}

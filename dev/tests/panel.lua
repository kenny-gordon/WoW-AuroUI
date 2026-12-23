-- M10: AuroPanel. The bar on either edge, every readout (values, warnings,
-- tooltips, clicks, failures), gold across characters, the Addons and Menu
-- menus, LibDataBroker feeds, the strips, the reserved space (waiting for
-- combat, kept in Edit Mode), the Blizzard frames that follow it, the shared
-- values AuroMaps reads, content widths, repair, profiles, and everything
-- released when AuroPanel turns off.
--
-- Blizzard frames AuroPanel moves or clicks are guarded: a field written onto
-- one fails the test.
-- Usage: lua dev/tests/panel.lua
local client = dofile("dev/tests/support/client.lua")
local unpack = table.unpack or unpack

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
env.GetUnitName = function() return "Test Character" end
local state = {
    combat = false, errors = {}, output = {}, writes = {}, timers = {}, worldMap = 0, calendar = 0, stopwatch = 0,
    bags = 0, friends = {}, micro = 0, launched = {}, money = 10203, fps = 60, latency = { 40, 80 },
    durability = { [1] = { 40, 100 }, [5] = { 90, 100 } }, xp = { 250, 1000 }, rested = 100, level = 10,
    tooltip = {}, collected = 0,
}
env.print = function(message) state.output[#state.output + 1] = message end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return 100 end
local function timer(fn)
    local t = { fn = fn }
    function t:Cancel() self.cancelled = true end
    state.timers[#state.timers + 1] = t
    return t
end
env.C_Timer = {
    After = function(_, fn) timer(fn) end,
    NewTimer = function(_, fn) return timer(fn) end,
    NewTicker = function(_, fn) local t = timer(fn); t.ticker = true; return t end,
}
-- Runs due timers; tickers run once per call.
local function runTimers()
    for _ = 1, 10 do
        local due = state.timers
        if #due == 0 then return end
        state.timers = {}
        local tickers = {}
        for _, t in ipairs(due) do
            if not t.cancelled then
                t.fn()
                if t.ticker and not t.cancelled then tickers[#tickers + 1] = t end
            end
        end
        if #state.timers == 0 then
            for _, t in ipairs(tickers) do state.timers[#state.timers + 1] = t end
            return
        end
        for _, t in ipairs(tickers) do state.timers[#state.timers + 1] = t end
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

-- The client --------------------------------------------------------------------------------------

env.UnitClass = function() return "Mage", "MAGE" end
env.UnitName = function() return "Me" end
env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
env.LOCALIZED_CLASS_NAMES_MALE = { MAGE = "Mage", WARRIOR = "Warrior" }
env.GetMinimapZoneText = function() return "Goldshire" end
env.GetZoneText = function() return "Elwynn Forest" end
env.GetSubZoneText = function() return "Goldshire" end
env.C_PvP = { GetZonePVPInfo = function() return state.pvp end }
env.C_Map = {
    GetBestMapForUnit = function() return 1429 end,
    GetPlayerMapPosition = function() return { GetXY = function() return 0.4531, 0.6208 end } end,
}
env.GetMoney = function() return state.money end
env.NUM_BAG_SLOTS = 4
env.C_Container = {
    GetContainerNumSlots = function(bag) return bag <= 1 and 16 or (bag == 4 and 20 or 0) end,
    GetContainerNumFreeSlots = function(bag)
        if bag == 4 then return 18, 1 end -- a quiver
        return state.free or 4, 0
    end,
}
env.GetInventoryItemDurability = function(slot)
    local entry = state.durability[slot]
    if entry then return entry[1], entry[2] end
end
env.GetInventoryItemCount = function() return state.ammo or 0 end
env.GetInventoryItemID = function(_, slot) return slot == 0 and state.ammoID or nil end
env.C_Item = {
    GetItemInfoInstant = function(id) return id, "Ammo", "Arrow", "", 0, 6, 2 end,
    GetItemCount = function(id) return id == 6265 and (state.shards or 0) or 0 end,
}
env.GetFramerate = function() return state.fps end
env.GetNetStats = function() return 0, 0, state.latency[1], state.latency[2] end
env.GetGameTime = function() return 21, 5 end
env.date = function(format) return format == "%H" and "14" or "07" end
env.C_FriendList = {
    GetNumOnlineFriends = function() return #state.friends end,
    GetNumFriends = function() return #state.friends + 1 end,
    GetFriendInfoByIndex = function(i)
        local name = state.friends[i]
        if name then return { name = name, connected = true, className = "Warrior", area = "Stormwind" } end
        return { name = "Offline", connected = false }
    end,
}
env.BNGetNumFriends = function() return 3, 1 end
env.IsInGuild = function() return state.guild == true end
env.GetNumGuildMembers = function() return 10, 2 end
env.GetGuildInfo = function() return "Aurors" end
env.GetGuildRosterInfo = function(i)
    if i <= 2 then return "Ally" .. i .. "-Realm", "", 0, 60, "", "Ironforge", "", "", true, 0, "MAGE" end
    return "Away" .. i, "", 0, 60, "", "", "", "", false, 0, "MAGE"
end
env.C_GuildInfo = {
    GetMOTD = function() state.motdReads = (state.motdReads or 0) + 1; return "Raid at eight" end,
    GuildRoster = function() state.roster = (state.roster or 0) + 1 end,
}
env.UnitLevel = function() return state.level end
env.GetMaxPlayerLevel = function() return 60 end
env.UnitXP = function() return state.xp[1] end
env.UnitXPMax = function() return state.xp[2] end
env.GetXPExhaustion = function() return state.rested end
for _, name in ipairs({ "ToggleWorldMap", "ToggleCalendar", "TimeManager_Toggle", "ToggleCharacter",
    "ToggleFriendsFrame", "ToggleGuildFrame" }) do
    env[name] = function() error("AuroPanel called " .. name .. " itself") end
end
env.ToggleAllBags = function() state.bags = state.bags + 1 end
env.C_AddOns = { IsAddOnLoaded = function() return false end }
env.collectgarbage = function(what)
    if what == "count" then return 2048 end
    if what == "collect" then state.collected = state.collected + 1 end
    return 0
end

local created = client.install(env)
client.methods.SetWordWrap = function() end
client.methods.SetFrameStrata = function(self, strata) self.strata = strata end
client.methods.SetClampedToScreen = function(self, value) self.clamped = value end
client.methods.EnableMouse = function() end
client.methods.SetToplevel = function() end
client.methods.SetMovable = function() end
client.methods.RegisterForDrag = function() end
client.methods.EnableMouseWheel = function() end
client.methods.SetOrientation = function() end
client.methods.SetThumbTexture = function() end
client.methods.GetRect = function() return 100, 200, 80, 20 end
client.methods.GetFrameStrata = function(self) return self.strata or "MEDIUM" end
client.methods.SetJustifyH = function() end
client.methods.SetAlpha = function(self, value) self.alpha = value end

-- GameTooltip keeps its lines.
local tip = env.GameTooltip
rawset(tip, "SetOwner", function(self, owner, anchor) self.owner, self.anchor = owner, anchor; state.tooltip = {} end)
rawset(tip, "GetOwner", function(self) return self.owner end)
rawset(tip, "ClearLines", function() state.tooltip = {} end)
rawset(tip, "SetText", function(_, text) state.tooltip[#state.tooltip + 1] = text end)
rawset(tip, "AddLine", function(_, text) state.tooltip[#state.tooltip + 1] = text end)
rawset(tip, "AddDoubleLine", function(_, left, right) state.tooltip[#state.tooltip + 1] = left .. " = " .. right end)
rawset(tip, "Hide", function(self) self.owner = nil; self.hidden = true end)
local function tooltipHas(text)
    for _, line in ipairs(state.tooltip) do
        if tostring(line):find(text, 1, true) then return true end
    end
    return false
end

-- Guarded Blizzard frames: AuroPanel may move them only through the engine.
local mockFields = { rotation = true, thickness = true, startPoint = true, endPoint = true, parent = true, hidden = true, points = true, point = true, events = true, scripts = true,
    width = true, height = true, scale = true, alpha = true, level = true, text = true, strata = true,
    texture = true, allPoints = true, enabled = true }
local function guarded(name, kind)
    local frame = client.widget(kind or "Frame", name, env.UIParent)
    local base = getmetatable(frame)
    setmetatable(frame, { __index = base.__index, __newindex = function(t, key, value)
        if not mockFields[key] then state.writes[#state.writes + 1] = name .. "." .. tostring(key) end
        rawset(t, key, value)
    end })
    env[name] = frame
    return frame
end
local function noWrites(where)
    assert(#state.writes == 0, where .. ": AuroPanel wrote to a frame it does not own: "
        .. table.concat(state.writes, ", "))
end

local UIParent = env.UIParent
local cluster = guarded("MinimapCluster")
cluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", 0, 0)
local buffs = guarded("BuffFrame")
buffs:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -230, -10)
local tracker = guarded("ObjectiveTrackerFrame")
tracker:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -80, -300)
local character = guarded("CharacterMicroButton", "Button")
-- Blizzard's buttons run its window code: only a secure click may reach them.
-- An addon's own call marks the action bars, which then break in combat.
local function secureOnly(frame, run)
    rawset(frame, "Click", function(_, mouse)
        assert(state.secure, "AuroPanel ran Blizzard's window code itself")
        run(mouse)
    end)
end
secureOnly(character, function() state.micro = state.micro + 1 end)
secureOnly(guarded("ProfessionMicroButton", "Button"), function() state.professions = (state.professions or 0) + 1 end)
secureOnly(guarded("GuildMicroButton", "Button"), function() state.guildWindow = (state.guildWindow or 0) + 1 end)
rawset(env.GuildMicroButton, "GetParent", function() return nil end)
secureOnly(guarded("QuickJoinToastButton", "Button"), function() state.friendsWindow = (state.friendsWindow or 0) + 1 end)
secureOnly(guarded("GameTimeFrame", "Button"), function() state.calendar = state.calendar + 1 end)
secureOnly(guarded("TimeManagerClockButton", "Button"), function() state.stopwatch = state.stopwatch + 1 end)
local zoneText = guarded("TestZoneTextButton", "Button")
secureOnly(zoneText, function() state.worldMap = state.worldMap + 1 end)
rawset(cluster, "ZoneTextButton", zoneText)
guarded("LegacyMicroButton", "Button")
guarded("HousingMicroButton", "Button"):Hide()
guarded("MainMenuMicroButton", "Button")
-- Blizzard makes this one but never adds it to Forever's menu.
rawset(guarded("AchievementMicroButton", "Button"), "GetParent", function() return nil end)
local compartment = guarded("AddonCompartmentFrame", "DropdownButton")
rawset(compartment, "registeredAddons", {
    { text = "|cff00ff00Bagger|r", icon = 133633, func = function(_, input) state.launched[#state.launched + 1] =
        "Bagger:" .. input.buttonName end },
    { text = "AuroUI", func = function() state.launched[#state.launched + 1] = "AuroUI" end },
})
rawset(compartment, "UpdateDisplay", function() end)
rawset(compartment, "RegisterAddon", function(self, data) table.insert(self.registeredAddons, data) end)

local libs = dofile("dev/tests/support/libs.lua")(env)
env.LibStub = libs.LibStub

-- AuroEngine and AuroPanel ------------------------------------------------------------------------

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
local engine, panel = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
env.AuroEngine = env.AuroEngine or engine
for _, file in ipairs({ "Readouts", "Menus", "Alerts", "Feeds", "Strips", "Bar", "Core" }) do
    load("AuroPanel/" .. file .. ".lua", "AuroPanel", panel)
end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
runTimers()
local Layout = engine.Layout
local function fire(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end
local function set(key, value)
    local ok, failure = engine:SetOption("AuroPanel", key, value)
    assert(ok, failure)
    runTimers()
end
local function text(id) return panel:Plain(id) end
local function widget(id) return panel.widgets[id] end
local function shown(id) return widget(id) ~= nil and not widget(id).hidden end
local function hover(id)
    local w = widget(id)
    w.scripts.OnEnter(w)
end
local function click(id, button)
    local w = widget(id)
    w.scripts.OnClick(w, button or "LeftButton")
end
-- The pointer goes onto region: the secure button slides under it, so region
-- is left at once. Then a real click, as SecureActionButtonTemplate does it.
local function point(region)
    region.scripts.OnEnter(region)
    local opener = env.AuroEngineOpener
    if opener and not opener.hidden then region.scripts.OnLeave(region) end
    return opener
end
local function secureClick(region, mouse)
    local opener = point(region)
    assert(opener and not opener.hidden, "the secure button lies over it")
    local suffix = mouse == "RightButton" and "2" or "1"
    assert(opener:GetAttribute("*type" .. suffix) == "click")
    state.secure = true
    opener:GetAttribute("*clickbutton" .. suffix):Click(mouse or "LeftButton")
    state.secure = false
    opener.scripts.PostClick(opener)
end
local function away()
    local opener = env.AuroEngineOpener
    if not opener.hidden then opener.scripts.OnLeave(opener) end
end
local function hexOf(color)
    return string.format("%02x%02x%02x", math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5),
        math.floor(color[3] * 255 + 0.5))
end
local function near(a, b) return math.abs(a - b) < 0.01 end
local function topOffset(frame) return frame.points[1][5] end
local function hasOutput(fragment)
    for _, line in ipairs(state.output) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end

-- Off -----------------------------------------------------------------------------------------

assert(#state.errors == 0, state.errors[1])
assert(env.AuroPanel == panel and panel.db, "AuroPanel is set up")
assert(not engine:IsModuleEnabled("AuroPanel"), "off until turned on")
assert(panel.frame == nil, "nothing is built while off")
assert(Layout:GetInset("TOP") == 0)
assert(topOffset(cluster) == 0)
noWrites("off")

-- On: the bar ---------------------------------------------------------------------------------

assert(engine:SetModuleEnabled("AuroPanel", true))
runTimers()
assert(#state.errors == 0, state.errors[1])
local bar = panel.frame
local selfTest = dofile("dev/tests/support/selftest.lua")
assert(selfTest(engine, "AuroPanel"):find("^pass The information bar is built with %d+ data feeds%.$"), "the module check")
-- The mock does not size a frame from two anchors: give the bar the screen width.
bar.width = UIParent:GetWidth()
panel:Layout()
assert(panel.active and bar and not bar.hidden, "the bar shows")
-- Aurochs: the bottom edge, 24 high, the XP strip (16) above it and a gap of 4.
assert(bar.points[1][1] == "BOTTOMLEFT" and bar.points[2][1] == "BOTTOMRIGHT", "full width on the bottom edge")
assert(bar.height == 24 and bar.strata == "LOW")
assert(Layout:GetInset("BOTTOM") == 24 + 16 + 4 and Layout:GetInset("TOP") == 0, "the bar, the strip and the gap")
assert(topOffset(cluster) == 0)
assert(engine.Cleaner:IsRequested("status"), "the strip stands in for Blizzard's status bars")
noWrites("on")
-- Classic and Modern: the top edge and no strip (AuroBars' status bars sit in Blizzard's place
-- above bar 1); Aurochs brings back the bottom edge and the strip.
assert(Layout:ApplyLayout("modern"))
assert(panel.db.edge == "TOP" and #panel:VisibleStrips() == 0 and Layout:GetInset("BOTTOM") == 0, "the top edge")
assert(Layout:GetInset("TOP") == 24 + 4, "the bar and the gap")
assert(not engine.Cleaner:IsRequested("status"), "AuroPanel no longer hides Blizzard's status bars")
assert(Layout:ApplyLayout("aurochs"))
assert(panel.db.edge == "BOTTOM" and Layout:GetInset("BOTTOM") == 24 + 16 + 4, "the bottom edge again")
assert(engine.Cleaner:IsRequested("status"), "the strip is back")
-- The rest checks the top edge: 22 high, a gap of 2, no strip.
set("edge", "TOP")
set("height", 22)
set("edgePadding", 2)
set("stripXP", false)
assert(not engine.Cleaner:IsRequested("status"), "no strip: Blizzard's come back")
set("stripHeight", 5)
assert(bar.points[1][1] == "TOPLEFT" and bar.points[2][1] == "TOPRIGHT", "full width on the top edge")
assert(bar.height == 22 and Layout:GetInset("BOTTOM") == 0)
-- PNL-07: the reserved strip is the bar and the gap; Blizzard frames follow it.
assert(Layout:GetInset("TOP") == 24, "the panel reserves its height and gap")
assert(topOffset(cluster) == -24, "the minimap clears the panel")
assert(topOffset(buffs) == -34 and topOffset(tracker) == -324, "buffs and the tracker clear it too")

-- PNL-02: the default readouts, in order.
for _, id in ipairs({ "location", "friends", "guild", "gold", "bags", "durability", "performance", "clock" }) do
    assert(shown(id), id .. " shows by default")
end
for _, id in ipairs({ "xp", "addons" }) do assert(not shown(id), id .. " is off by default") end
-- Aurochs: the panel hosts the micro menu and bags; Action Bars' step aside.
assert(Layout:GetActiveLayout() == "aurochs" and shown("menu"), "the Menu readout stands in for the micro menu")
assert(Layout:GetShared("panelMenus") == true, "AuroBars' micro menu and bag bar step aside")
local edgeBefore = panel.db.edge
assert(Layout:ApplyLayout("modern") and not shown("menu") and Layout:GetShared("panelMenus") == nil, "Blizzard's own there")
assert(Layout:ApplyLayout("aurochs") and Layout:GetShared("panelMenus") == true)
panel.db.menusInPanel = false
panel:Apply()
assert(not shown("menu") and Layout:GetShared("panelMenus") == nil, "the switch gives them back")
panel.db.menusInPanel = true
panel.db.edge = edgeBefore
panel:Apply()
assert(not shown("ammo") and not shown("shards"), "a mage has no ammo or soul shards")
assert(text("location") == "Zone: Goldshire")
state.pvp = "hostile"
fire("ZONE_CHANGED")
assert(widget("location").text:GetText():find("|cff" .. hexOf(panel.RED) .. "Goldshire", 1, true), "hostile zones are red")
state.pvp = nil
fire("ZONE_CHANGED")
-- While the world loads the minimap's name can be empty: the zone name is used,
-- then the last name read; nothing is reported.
local zoneWarnings, minimapZone, zoneText = engine.Log:Count("warn"), env.GetMinimapZoneText, env.GetZoneText
env.GetMinimapZoneText = function() return "" end
env.GetZoneText = function() return "Elwynn Forest" end
fire("ZONE_CHANGED")
assert(text("location") == "Zone: Elwynn Forest", "an empty minimap name falls back to the zone name")
env.GetZoneText = function() return "" end
fire("ZONE_CHANGED_NEW_AREA")
assert(text("location") == "Zone: Elwynn Forest", "with no name at all the last one stays")
assert(engine.Log:Count("warn") == zoneWarnings, "an empty zone name is not a failure")
env.GetMinimapZoneText, env.GetZoneText = minimapZone, zoneText
fire("ZONE_CHANGED")
assert(text("location") == "Zone: Goldshire")
assert(text("gold") == "Gold: 1g 2s 3c")
assert(text("bags") == "Bags: 8/32 free +18 special", text("bags"))
assert(text("durability") == "Durability: 40%")
assert(text("performance") == "Performance: 60 fps / 80 ms")
assert(text("clock") == "Time: 14:07", "local time, 24-hour")
assert(text("friends") == "Friends: 1 online", "Battle.net friends count")
assert(text("guild") == "Guild: No guild")
-- Equal widths across the bar.
local widths = widget("location").width
assert(near(widths, widget("clock").width), "equal widths")

-- Colors: values in the accent, warnings in green, yellow and red.
local accent = engine.Skin:GetColors("AuroPanel").accent
assert(widget("gold").text:GetText():find("|cff" .. hexOf(accent) .. "1g", 1, true), "gold in the accent")
assert(widget("durability").text:GetText():find("|cff" .. hexOf(panel.YELLOW) .. "40%", 1, true),
    "40% durability warns yellow")
state.durability[1] = { 20, 100 }
fire("UPDATE_INVENTORY_DURABILITY")
assert(widget("durability").text:GetText():find("|cff" .. hexOf(panel.RED) .. "20%", 1, true), "20% is red")
-- Bags warn on general-purpose slots only: the quiver's free slots do not count.
state.free = 1
fire("BAG_UPDATE_DELAYED")
assert(text("bags") == "Bags: 2/32 free +18 special")
assert(widget("bags").text:GetText():find("|cff" .. hexOf(panel.RED), 1, true), "2 of 32 general slots is red")
state.free = nil
fire("BAG_UPDATE_DELAYED")

-- Value colors and labels.
set("valueColor", "white")
assert(widget("gold").text:GetText():find(":|r 1g", 1, true), "white values have no color code")
set("valueColor", "class")
assert(widget("gold").text:GetText():find("|cff40c7eb1g", 1, true), "class color")
set("labels", false)
assert(text("gold") == "1g 2s 3c", "no labels")
set("labels", true)
set("valueColor", "accent")

-- The clock: realm time and 12-hour.
set("clockSource", "realm")
assert(text("clock") == "Time: 21:05")
set("clock24", false)
assert(text("clock") == "Time: 9:05 PM")
set("clockSource", "local")
set("clock24", true)

-- PNL-04: tooltips and clicks --------------------------------------------------------------------

hover("location")
assert(tip.owner == widget("location") and tip.anchor == "ANCHOR_BOTTOM", "tooltips open away from the edge")
assert(tooltipHas("Coordinates = 45.3, 62.1") and tooltipHas("Click: world map"))
secureClick(widget("location"))
assert(state.worldMap == 1)
assert(tip.owner == widget("location"), "the tooltip stays while the secure button is under the pointer")
away()
assert(tip.owner == nil and env.AuroEngineOpener.hidden, "leaving hides the tooltip and the secure button")
secureClick(widget("durability"))
assert(state.micro == 1, "Durability opens the character window")
away()
secureClick(widget("friends"))
away()
assert(state.friendsWindow == 1)
-- Combat takes the secure button away before the lockdown, and none comes back until it ends.
point(widget("location"))
fire("PLAYER_REGEN_DISABLED")
assert(env.AuroEngineOpener.hidden, "gone as combat starts")
state.combat = true
point(widget("location"))
assert(env.AuroEngineOpener.hidden, "not in combat")
click("location")
assert(state.worldMap == 1 and hasOutput("after combat"))
state.combat = false
-- Still on the readout when combat ends: the button comes back by itself.
fire("PLAYER_REGEN_ENABLED")
assert(env.AuroEngineOpener.hidden, "not once the pointer went elsewhere")
state.combat = true
point(widget("location"))
state.combat = false
widget("location").mouseOver = true
fire("PLAYER_REGEN_ENABLED")
assert(not env.AuroEngineOpener.hidden, "back after combat")
widget("location").mouseOver = nil
away()
state.output = {}

hover("durability")
assert(tooltipHas("Head = 20%") and tooltipHas("Chest = 90%"))
hover("performance")
assert(tooltipHas("Home latency = 40 ms") and tooltipHas("Addon memory = 2.0 MB"))
click("performance")
assert(state.collected == 1 and hasOutput("freed"), "click frees addon memory")
state.combat = true
click("performance")
assert(state.collected == 1, "never in combat")
state.combat = false
secureClick(widget("clock"))
secureClick(widget("clock"), "RightButton")
away()
assert(state.calendar == 1 and state.stopwatch == 1, "calendar and stopwatch")
click("bags")
assert(state.bags == 1)
-- A bag module's own toggle wins over Blizzard's (AuroBags' bagToggle).
local ownToggle = 0
assert(engine.Layout:Publish("AuroBags", "bagToggle", function() ownToggle = ownToggle + 1 end))
click("bags")
assert(ownToggle == 1 and state.bags == 1, "the published toggle, not ToggleAllBags")
engine.Layout:Publish("AuroBags", "bagToggle", nil)
click("bags")
assert(state.bags == 2, "Blizzard's again once withdrawn")

-- Friends and guild.
state.friends = { "Buddy" }
fire("FRIENDLIST_UPDATE")
assert(text("friends") == "Friends: 2 online")
hover("friends")
assert(tooltipHas("Buddy|r = Stormwind") and tooltipHas("Battle.net = 1 online"))
state.guild = true
fire("GUILD_ROSTER_UPDATE")
assert(text("guild") == "Guild: 2 online")
hover("guild")
assert(state.roster == 1, "hovering asks for the roster")
assert(tooltipHas("Aurors") and tooltipHas("Raid at eight") and tooltipHas("Ally1 (60)|r = Ironforge"))
hover("guild")
assert(state.roster == 1, "at most every 15 seconds")
-- The message of the day is read out of combat only (ADDON_ACTION_BLOCKED otherwise).
local reads = state.motdReads
state.combat = true
fire("GUILD_ROSTER_UPDATE")
hover("guild")
assert(state.motdReads == reads and tooltipHas("Raid at eight"), "the last message is kept in combat")
state.combat = false

-- Gold across characters (account-wide, never in a profile).
local gold = panel.store.global.gold
local key = panel.store.keys.char
assert(gold[key] and gold[key].copper == 10203 and gold[key].class == "MAGE", "this character's gold is saved")
gold["Alt - Test Realm"] = { copper = 50000, class = "WARRIOR" }
state.money = 20203
fire("PLAYER_MONEY")
assert(text("gold") == "Gold: 2g 2s 3c" and gold[key].copper == 20203)
hover("gold")
assert(tooltipHas("Session = +1g 0s 0c"), "this session's change")
assert(tooltipHas("Alt - Test Realm|r = 5g 0s 0c") and tooltipHas("Total = 7g 2s 3c"), "every character and the total")
assert(panel.db.gold == nil, "gold is not in the profile")

-- A failing readout shows Unavailable and reports once; the rest carry on.
widget("gold").scripts.OnLeave(widget("gold"))
local warnings = engine.Log:Count("warn")
local getMoney = env.GetMoney
env.GetMoney = function() error("boom") end
fire("PLAYER_MONEY")
fire("PLAYER_MONEY")
assert(text("gold") == "Gold: Unavailable" and text("location") == "Zone: Goldshire")
assert(engine.Log:Count("warn") == warnings + 1, "reported once")
env.GetMoney = getMoney
fire("PLAYER_MONEY")
assert(text("gold") == "Gold: 2g 2s 3c")

-- The tick: performance and the clock refresh once a second.
state.fps = 20
runTimers()
assert(text("performance") == "Performance: 20 fps / 80 ms", "the tick refreshed it")
assert(widget("performance").text:GetText():find("|cff" .. hexOf(panel.RED), 1, true), "20 fps is red")
state.fps = 60
runTimers()

-- XP, off by default.
set("show.xp", true)
assert(shown("xp") and text("xp") == "XP: 25.0% (+10%)")
set("show.xp", false)

-- Ammo: hunters, or a projectile in the ammo slot (slot 0 is not reliably the ammo slot).
env.UnitClass = function() return "Hunter", "HUNTER" end
fire("PLAYER_EQUIPMENT_CHANGED")
runTimers()
assert(shown("ammo") and text("ammo") == "Ammo: No ammo", "a hunter sees ammo")
state.ammoID, state.ammo = 2512, 150
fire("UNIT_INVENTORY_CHANGED", "player")
assert(text("ammo") == "Ammo: 150")
env.UnitClass = function() return "Mage", "MAGE" end
state.ammoID = nil
fire("PLAYER_EQUIPMENT_CHANGED")
runTimers()
assert(not shown("ammo"))

-- PNL-03: menus ----------------------------------------------------------------------------

assert(shown("menu"), "on with the micro menu in the panel (Aurochs)")
click("menu")
local menu = panel.menu
assert(menu and not menu.hidden and menu.kind == "micro")
assert(menu.rows[1].text:GetText() == "Character")
local micros = {}
for _, entry in ipairs(panel.MicroEntries()) do micros[#micros + 1] = entry.text end
assert(table.concat(micros, ",") == "Character,Professions,Legacy,Game Menu",
    "the buttons Blizzard's menu shows, in its order: " .. table.concat(micros, ","))
secureClick(menu.rows[1])
assert(state.micro == 2 and menu.hidden and env.AuroEngineOpener.hidden,
    "a secure click on Blizzard's button, and the menu closes")
click("menu")
secureClick(menu.rows[2])
assert(state.professions == 1 and menu.hidden)
assert(not client.lockdown:IsProtected(menu) and not client.lockdown:IsProtected(bar),
    "the secure button must not lock the menu or the bar in combat")
state.output = {}
state.combat = true
click("menu")
point(menu.rows[1])
assert(env.AuroEngineOpener.hidden)
menu.rows[1].scripts.OnClick(menu.rows[1], "LeftButton")
assert(state.micro == 2 and menu.hidden and hasOutput("after combat"), "never in combat")
state.combat = false
set("menusInPanel", false)
assert(not shown("menu"))
noWrites("menu")
set("menusInPanel", true)

-- Blizzard's popups at a hidden micro button move to the Menu readout.
local talents = guarded("TalentMicroButton", "Button")
local active = {}
rawset(env, "HelpTip", { framePool = { EnumerateActive = function() return pairs(active) end } })
local function mouse(frame) rawset(frame, "EnableMouse", function(self, on) rawset(self, "mouse", on) end) end
local function popup(region, words)
    local tip = client.widget("Frame", nil, UIParent)
    tip.CloseButton, tip.OkayButton = client.widget("Button", nil, tip), false
    mouse(tip)
    mouse(tip.CloseButton)
    tip.info, tip.relativeRegion = { text = words }, region
    tip:SetScript("OnHide", function(self) self.info = nil; active[self] = nil end)
    return tip
end
env.HelpTip.Show = function(_, tip) active[tip] = true end
panel:HookAlerts()
local tipOne, other = popup(talents, "You have unspent Talent points."), popup(UIParent, "Something else.")
env.HelpTip:Show(other)
env.HelpTip:Show(tipOne)
assert(tipOne.alpha ~= 0 and text("menu") == "Menu: Open", "left alone while its button is in sight")
talents:Hide()
assert(tipOne.alpha == 0 and tipOne.mouse == false and tipOne.CloseButton.mouse == false, "no popup over nothing")
assert(tipOne.info and not tipOne.hidden, "still open for Blizzard")
assert(other.alpha ~= 0, "other popups are not touched")
-- The button itself stays shown: Action Bars hides the frame around it.
rawset(talents, "hidden", false)
local holder = client.widget("Frame", nil, UIParent)
holder:Hide()
talents:SetParent(holder)
panel:ScanAlerts()
panel:RefreshMicroMenu()
assert(tipOne.alpha == 0 and text("menu") == "Menu: Talents", text("menu"))
click("menu")
local talentRow
for _, row in ipairs(menu.rows) do
    if not row.hidden and row.text:GetText() == "Talents" then talentRow = row end
end
assert(talentRow and talentRow.entry.alert == "You have unspent Talent points.")
click("menu")
set("menusInPanel", false)
assert(tipOne.alpha == 1 and tipOne.mouse == true, "the popup comes back with the micro menu")
set("menusInPanel", true)
assert(tipOne.alpha == 0 and text("menu") == "Menu: Talents")
tipOne:Hide()
assert(tipOne.alpha == 1 and tipOne.CloseButton.mouse == true, "given back for its next use")
assert(text("menu") == "Menu: Open" and #panel.Alerts() == 0)
rawset(talents, "GetParent", function() return nil end)
noWrites("alerts")

-- Feeds: a LibDataBroker data source and launcher.
local ldb = env.LibStub("LibDataBroker-1.1")
local feed = ldb:NewDataObject("Coins", { type = "data source", text = "12", label = "Coins",
    OnClick = function() state.launched[#state.launched + 1] = "Coins" end })
ldb:NewDataObject("Bagger", { type = "launcher", icon = 133633, OnClick = function() end })
ldb:NewDataObject("Mounts", { type = "launcher", icon = 1, label = "Mounts",
    OnClick = function(_, button) state.launched[#state.launched + 1] = "Mounts:" .. button end })
runTimers()
assert(panel.feeds.Coins and panel.feeds.Mounts, "feeds are found")
assert(not shown("feed:Coins"), "feeds are off until chosen")
panel:ToggleFeedWindow()
local feedWindow = env.AuroPanelFeeds
assert(feedWindow and not feedWindow.hidden)
local coinsRow = feedWindow.rows.Coins
coinsRow.scripts.OnClick(coinsRow)
assert(panel.db.feeds.Coins == true and shown("feed:Coins") and text("feed:Coins") == "Coins: 12")
feed.text = "15"
assert(text("feed:Coins") == "Coins: 15", "attribute changes refresh it")
click("feed:Coins")
assert(state.launched[#state.launched] == "Coins")
panel:ToggleFeedWindow()

-- Addons: compartment entries and launchers, each addon once.
local entries = panel.AddonEntries()
local names = {}
for _, entry in ipairs(entries) do names[#names + 1] = entry.name end
assert(table.concat(names, ",") == "AuroUI,Bagger,Mounts", table.concat(names, ","))
-- AuroMaps asks for the Addons readout.
assert(Layout:GetShared("panelAddons") == nil)
Layout:Publish("AuroMaps", "minimapAddons", "panel")
runTimers()
assert(shown("addons") and text("addons") == "Addons: 3")
assert(Layout:GetShared("panelAddons") == true, "AuroMaps may hide its button")
click("addons")
assert(menu.kind == "addons" and menu.rows[2].text:GetText() == "|cff00ff00Bagger|r")
menu.rows[2].scripts.OnClick(menu.rows[2], "RightButton")
assert(state.launched[#state.launched] == "Bagger:RightButton", "Blizzard's menu shape")
click("addons")
menu.rows[3].scripts.OnClick(menu.rows[3], "LeftButton")
assert(state.launched[#state.launched] == "Mounts:LeftButton", "launchers too")
compartment:RegisterAddon({ text = "Zeta", func = function() end })
assert(text("addons") == "Addons: 4", "late compartment entries")
Layout:Publish("AuroMaps", "minimapAddons", nil)
runTimers()
assert(not shown("addons") and Layout:GetShared("panelAddons") == nil)

-- PNL-09: shared values.
assert(Layout:GetShared("panelClock") == true and Layout:GetShared("panelEdge") == "TOP")
set("show.clock", false)
assert(Layout:GetShared("panelClock") == nil, "AuroMaps shows its clock again")
set("show.clock", true)

-- Content widths: short readouts keep their natural width.
-- The mock measures color codes as text: a wider bar leaves room for short ones.
bar.width = 4000
set("sizing", "content")
do
    local natural, total, sizes = 0, 0, {}
    for id, w in pairs(panel.widgets) do
        if not w.hidden then
            total = total + w.width
            sizes[w.width] = true
            if near(w.width, w.text:GetStringWidth() + 16) then natural = natural + 1 end
        end
    end
    local distinct = 0
    for _ in pairs(sizes) do distinct = distinct + 1 end
    assert(natural >= 1 and distinct >= 2, "short readouts keep their natural width")
    assert(total <= bar:GetWidth(), "the readouts fit the bar")
end
set("sizing", "equal")
bar.width = UIParent:GetWidth()

-- PNL-08: strips ------------------------------------------------------------------------------

set("stripXP", true)
local strip = nil
for _, frame in ipairs(created) do
    if frame.parent == bar and frame.kind == "Frame" and frame.points[1] and frame.points[1][3] == "BOTTOMLEFT" then
        strip = frame
    end
end
assert(strip and not strip.hidden and strip.height == 5, "the XP strip hangs below a top panel")
assert(Layout:GetInset("TOP") == 29, "the strip is part of the reserved space")
assert(topOffset(cluster) == -29)
strip.scripts.OnEnter(strip)
assert(tooltipHas("Level 10") and tooltipHas("Rested: 100"))
strip.scripts.OnLeave(strip)
-- Finished quests: the tooltip says how many quests make up the experience waiting in them.
-- Quests that give no experience are not counted.
local questLog = {
    { questID = 1, xp = 120 }, { questID = 2, xp = 80 }, { isHeader = true }, { questID = 3, xp = 0 },
    { questID = 4, xp = 50, open = true },
}
env.C_QuestLog = {
    GetNumQuestLogEntries = function() return #questLog end,
    GetInfo = function(i) return questLog[i] end,
    ReadyForTurnIn = function(id) return questLog[id >= 3 and id + 1 or id].open ~= true end,
}
env.GetQuestLogRewardXP = function(id) return questLog[id >= 3 and id + 1 or id].xp end
fire("QUEST_LOG_UPDATE")
strip.scripts.OnEnter(strip)
assert(tooltipHas("2 quests to hand in: 200"), "the quest count with the experience")
strip.scripts.OnLeave(strip)
questLog[2].xp = 0
fire("QUEST_LOG_UPDATE")
strip.scripts.OnEnter(strip)
assert(tooltipHas("1 quest to hand in: 120"), "one quest")
strip.scripts.OnLeave(strip)
env.C_QuestLog, env.GetQuestLogRewardXP = nil, nil
fire("QUEST_LOG_UPDATE")
-- PNL-10: purple by default, the class color on request; a new level flashes the strip.
local xpStrip = panel.StripFrames().xp
assert(near(xpStrip.bar.barColor[1], 0.58), "purple by default")
set("stripClassColor", true)
assert(near(xpStrip.bar.barColor[1], 0.25) and near(xpStrip.bar.barColor[3], 0.92), "the class color")
set("stripClassColor", false)
fire("PLAYER_LEVEL_UP")
assert(xpStrip.flash.alpha == 0.6, "a new level flashes the strip")
runTimers()
assert(xpStrip.flash.alpha == 0, "and the flash fades")
state.level = 60
fire("PLAYER_LEVEL_UP")
assert(strip.hidden and Layout:GetInset("TOP") == 24, "no XP strip at the level cap")
state.level = 10
fire("PLAYER_XP_UPDATE")
-- The panel controls the bars it shows: panelProgress tells AuroBars to step aside while any is
-- on (whether or not it has a reading), and its settings never wait for AuroBars.
assert(Layout:GetShared("panelProgress") == true, "the panel shows progress bars")
local stripToggle
for _, entry in ipairs(engine.modules.AuroPanel.options.settings) do
    if entry.key == "stripXP" then stripToggle = entry end
end
assert(not stripToggle.disabled, "the panel's own settings, never waiting for AuroBars")
assert(panel.db.stripReputation and panel.db.stripHonor, "reputation and honor on by default too")
set("stripReputation", false)
set("stripHonor", false)
assert(Layout:GetShared("panelProgress") == true, "experience is still on")
set("stripXP", false)
assert(Layout:GetShared("panelProgress") == nil, "none on: AuroBars' come back")
set("stripXP", true)
-- A watched faction: its bar's fill is anchored to its row (only experience has extra bands).
env.C_Reputation = { GetWatchedFactionData = function()
    return { name = "Orgrimmar", reaction = 6, currentReactionThreshold = 9000, nextReactionThreshold = 21000,
        currentStanding = 14250, factionID = 76 }
end }
set("stripReputation", true)
assert(Layout:GetShared("panelProgress") == true)
local repStrip = panel.StripFrames().reputation
assert(repStrip and repStrip.frame:IsShown() and #repStrip.bar.points == 2, "the reputation fill has a size")
assert(repStrip.bar.value == 5250 and select(2, repStrip.bar:GetMinMaxValues()) == 12000, "43.8%")
-- The bars' text: the readouts' font and size, smaller only on a thin bar; an outline only on a
-- bright fill.
local function repFont() return repStrip.text:GetFont() end
local readoutFont = widget("gold").text:GetFont()
set("stripHeight", 16)
local font, size, flags = repFont()
assert(font == readoutFont and size == panel.db.fontSize and flags == "", "the readouts' font and size, no outline")
set("stripHeight", 13)
assert(select(2, repFont()) == 9, "a thinner bar: smaller text")
set("stripHeight", 5)
assert(select(2, repFont()) == 8, "never under 8")
env.FACTION_BAR_COLORS = { [6] = { r = 1, g = 0.95, b = 0.4 } }
fire("UPDATE_FACTION")
assert(select(3, repFont()) == "OUTLINE", "an outline on a bright fill")
env.FACTION_BAR_COLORS = nil
fire("UPDATE_FACTION")
assert(select(3, repFont()) == "", "and none again on a darker one")
set("stripReputation", false)
env.C_Reputation = nil
set("stripXP", false)
-- PNL-07: combat, Edit Mode and the bottom edge ------------------------------------------------

-- The panel updates in combat; its inset waits.
state.combat = true
set("height", 30)
assert(bar.height == 30, "the bar itself resizes in combat")
assert(Layout:GetInset("TOP") == 24 and topOffset(cluster) == -24, "the inset waits for combat")
state.combat = false
engine.events.scripts.OnEvent(engine.events, "PLAYER_REGEN_ENABLED")
runTimers()
assert(Layout:GetInset("TOP") == 32 and topOffset(cluster) == -32, "and applies after it")
set("height", 22)

-- Edit Mode hides the panel but keeps its space.
engine.EditMode:Set(true)
runTimers()
assert(bar.hidden and Layout:GetInset("TOP") == 24, "hidden in Edit Mode, the space kept")
engine.EditMode:Set(false)
runTimers()
assert(not bar.hidden, "back after Edit Mode")

-- Not reserving space.
set("reserveSpace", false)
assert(Layout:GetInset("TOP") == 0 and topOffset(cluster) == 0)
set("reserveSpace", true)

-- The bottom edge.
set("edge", "BOTTOM")
assert(bar.points[1][1] == "BOTTOMLEFT" and bar.points[2][1] == "BOTTOMRIGHT")
assert(Layout:GetInset("BOTTOM") == 24 and Layout:GetInset("TOP") == 0, "the space moves with the panel")
assert(topOffset(cluster) == 0, "top frames go back")
assert(Layout:GetShared("panelEdge") == "BOTTOM")
hover("location")
assert(tip.anchor == "ANCHOR_TOP")
set("edge", "TOP")
noWrites("edges")

-- Repair and profiles ---------------------------------------------------------------------------

local saved = panel.db
saved.height, saved.edge, saved.show.gold, saved.feeds.Bad = 500, "LEFT", "yes", "no"
local fixed = panel:Repair(saved)
assert(#fixed == 3 and saved.height == 24 and saved.edge == "BOTTOM" and saved.show.gold == true)
assert(saved.feeds.Bad == nil and saved.feeds.Coins == true)

-- Off: everything released --------------------------------------------------------------------

assert(engine:SetModuleEnabled("AuroPanel", false))
runTimers()
assert(bar.hidden and not panel.active)
assert(Layout:GetInset("TOP") == 0 and Layout:GetInset("BOTTOM") == 0, "the space is given back")
assert(topOffset(cluster) == 0 and topOffset(buffs) == -10, "Blizzard's frames go back")
assert(Layout:GetShared("panelClock") == nil and Layout:GetShared("panelEdge") == nil)
assert(not engine.ModuleHandle.IsTicking(panel.handle, "tick"), "the tick stops")
local before = text("gold")
state.money = 1
fire("PLAYER_MONEY")
assert(text("gold") == before, "no events while off")
noWrites("off again")
assert(#state.errors == 0, state.errors[1])

print("AuroPanel: the bar on both edges, readouts, warnings, tooltips and clicks, gold across characters, menus, data feeds, strips, reserved space in combat and Edit Mode, shared values, widths, repair and release passed")

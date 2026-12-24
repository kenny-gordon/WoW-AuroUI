-- M7: AuroBars. Blizzard's own action, pet and stance buttons on AuroBars'
-- secure bars: adoption and live restore, the actionpage each button gets
-- (fixed pages, bar 1's page driver and snippet), the grid, the Aurochs layout
-- and its stacking, moved bars, the bottom stack, visibility drivers, stance
-- forms, Blizzard's bars parked, Edit Mode, combat deferral, first-run
-- toggles, short hotkeys, repair and profiles. The buttons (step 2): the
-- flat skin and its live restore, Masque, the equipped border, range tint,
-- long-cooldown desaturation, empty buttons and the cursor, hotkeys, the
-- range dot, macro names, text sizes, cooldown numbers and extra buttons.
-- Step 3: the engine's progress readers, the status bars and Blizzard's
-- status bars parked, the micro menu and bag bar placed and given back (and
-- left on the vehicle bar), fading and its driver, free bag slots, Quick
-- Keybind and the repair of the new settings.
-- Usage: lua dev/tests/bars.lua
local unpack = table.unpack or unpack
local client = dofile("dev/tests/support/client.lua")

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
env.KEY_PAGEUP = "Seite Auf"
local state = { combat = false, errors = {}, output = {}, forms = 3, toggles = { true, true, true, true, true, false } }
local secret = setmetatable({}, { __tostring = function() return "secret" end })
env.print = function(message) state.output[#state.output + 1] = message end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return 100 end
env.C_Timer = { After = function(_, fn) fn() end }
env.hooksecurefunc = function(object, method, hook)
    if type(object) == "string" then object, method, hook = env, object, method end
    local original = object[method]
    rawset(object, method, function(...)
        local result = { original(...) }
        hook(...)
        return unpack(result)
    end)
end
env.UIParent = client.widget("Frame", "UIParent")
env.UIParent.width, env.UIParent.height = 1000, 600
local created = client.install(env)
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.LibStub = function(name, silent)
    if name == "Masque" then return state.masque end
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function(value) return value == secret end } }
end
client.methods.SetAlpha = function(self, value) self.alpha = value end
client.methods.SetFrameRef = function(self, name, frame)
    self.refs = self.refs or {}
    self.refs[name] = frame
end
client.methods.GetFrameRef = function(self, name) return self.refs and self.refs[name] end
client.methods.EnableMouse = function(self, on) self.mouse = on end
client.methods.IsMouseEnabled = function(self) return self.mouse ~= false end
-- Attribute changes make Blizzard's buttons update their action.
client.methods.SetAttribute = function(self, key, value)
    self.attributes = self.attributes or {}
    self.attributes[key] = value
    self.updates = (self.updates or 0) + 1
end
-- Secure snippets run on this client.
env.SecureHandlerExecute = function(frame) frame:SetAttribute("auro-probe", 1) end
env.GetNumShapeshiftForms = function() return state.forms end
env.GetActionBarToggles = function() return unpack(state.toggles) end
env.C_CVar = {
    GetCVar = function(name)
        if name == "displayFreeBagSlots" then return state.freeSlots end
        return state.hold
    end,
    SetCVar = function(name, value)
        if name == "displayFreeBagSlots" then state.freeSlots = value else state.hold = value end
    end,
}
state.hold = "0"
state.cooldowns, state.actions = {}, {}
-- Experience and reputation, as the client reports them.
state.level, state.xp, state.xpMax, state.rested = 20, 500, 2000, 300
env.UnitLevel = function() return state.level end
env.GetMaxLevelForPlayerExpansion = function() return 60 end
env.UnitXP = function() return state.xp end
env.UnitXPMax = function() return state.xpMax end
env.GetXPExhaustion = function() return state.rested end
-- Experience off until the status bar tests, so the stack above is the bars' alone.
state.xpOff = true
env.IsXPUserDisabled = function() return state.xpOff end
env.UnitHonor = function() return 40 end
env.UnitHonorMax = function() return 100 end
env.UnitHonorLevel = function() return 3 end
env.FACTION_STANDING_LABEL5 = "Friendly"
env.FACTION_BAR_COLORS = { [5] = { r = 0, g = 0.6, b = 0.1 } }
env.FACTION_STANDING_INCREASED = "Reputation with %s increased by %d."
state.factions = { { name = "Darnassus", factionID = 69 }, { name = "Stormwind", factionID = 72 } }
env.C_Reputation = {
    GetWatchedFactionData = function()
        if not state.watched then return nil end
        return { name = state.watched, reaction = 5, currentReactionThreshold = 3000, nextReactionThreshold = 9000,
            currentStanding = 4500, factionID = 69 }
    end,
    GetNumFactions = function() return #state.factions end,
    GetFactionDataByIndex = function(i) return state.factions[i] end,
    SetWatchedFactionByIndex = function(i) state.watched = state.factions[i].name end,
}
env.UnitExists = function(unit) return unit == "target" and state.target or false end
env.SecureCmdOptionParse = function(condition) return state.condition end
state.freeSlots = "0"
env.RANGE_INDICATOR = "\226\151\143"
env.ACTIONBAR_HOTKEY_FONT_COLOR = { GetRGB = function() return 0.6, 0.6, 0.6 end }
env.RED_FONT_COLOR = { GetRGB = function() return 1, 0.1, 0.1 end }
env.C_ActionBar = { GetActionCooldown = function(action) return state.cooldowns[action] or { startTime = 0, duration = 0 } end }
env.GetCursorInfo = function() return state.cursor end
-- Blizzard's helpers, as ActionButton.lua has them.
env.ActionButton_UpdateRangeIndicator = function(self, checksRange, inRange)
    if checksRange and not inRange then self.HotKey:SetVertexColor(1, 0.1, 0.1) else self.HotKey:SetVertexColor(0.6, 0.6, 0.6) end
end
env.ActionButton_UpdateCooldown = function() end
env.ActionButton_UpdateCooldownNumberHidden = function(self) self.cooldown:SetHideCountdownNumbers(state.cvarHide == true) end
client.methods.GetAlpha = function(self) return self.alpha or 1 end
client.methods.SetAtlas = function(self, atlas) self.atlas, self.colorTexture = atlas, nil end
client.methods.GetAtlas = function(self) return self.atlas end
client.methods.SetBlendMode = function(self, mode) self.blend = mode end
client.methods.GetBlendMode = function(self) return self.blend or "BLEND" end
client.methods.SetDesaturated = function(self, on) self.desaturated = on end
client.methods.GetVertexColor = function(self) return unpack(self.vertexColor or { 1, 1, 1, 1 }) end
client.methods.RemoveMaskTexture = function(self, mask) self.mask = nil end
client.methods.AddMaskTexture = function(self, mask) self.mask = mask end
client.methods.SetHideCountdownNumbers = function(self, hide) self.hideNumbers = hide end
client.methods.GetFontObject = function(self) return self.fontObject end
client.methods.SetFontObject = function(self, object) self.fontObject, self.font = object, nil end
client.methods.SetJustifyH = function(self, justify) self.justify = justify end
client.methods.GetJustifyH = function(self) return self.justify or "CENTER" end
client.methods.GetNormalTexture = function(self) return self.NormalTexture end
client.methods.GetHighlightTexture = function(self) return self.highlightTexture end
client.methods.GetPushedTexture = function(self) return self.pushedTexture end
client.methods.GetCheckedTexture = function(self) return self.checkedTexture end

-- Blizzard's bars: each button sits in its own container on the bar.
local function nativeBar(name, prefix, count, size)
    local bar = client.widget("Frame", name, env.UIParent)
    env[name] = bar
    for i = 1, count do
        local container = client.widget("Frame", name .. "ButtonContainer" .. i, bar)
        env[name .. "ButtonContainer" .. i] = container
        local button = client.widget("CheckButton", prefix .. i, container)
        button.width, button.height = size, size
        button:SetPoint("CENTER", container, "CENTER", 0, 0)
        button.HotKey = client.widget("FontString", nil, button)
        button.HotKey.text = "SHIFT-" .. i
        button.HotKey.fontObject = "NumberFontNormalSmallGray"
        button.HotKey:SetPoint("TOPRIGHT", button, "TOPRIGHT", -4, -5)
        button.Count = client.widget("FontString", nil, button)
        button.Count.fontObject = "NumberFontNormal"
        button.Name = client.widget("FontString", nil, button)
        button.icon = client.widget("Texture", nil, button)
        button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
        button.IconMask = client.widget("MaskTexture", nil, button)
        button.icon.mask = button.IconMask
        button.cooldown = client.widget("Cooldown", nil, button)
        button.cooldown:SetPoint("CENTER", button, "CENTER", 0, 0)
        button.Border = client.widget("Texture", nil, button)
        button.Border:Hide()
        for _, key in ipairs({ "NormalTexture", "SlotArt", "SlotBackground", "Flash" }) do
            button[key] = client.widget("Texture", nil, button)
            button[key].atlas = "UI-HUD-ActionBar-" .. key
        end
        for _, key in ipairs({ "highlightTexture", "pushedTexture", "checkedTexture" }) do
            button[key] = client.widget("Texture", nil, button)
            button[key].atlas = "UI-HUD-ActionBar-IconFrame-" .. key
        end
        button.checkedTexture.blend = "ADD"
        button.action, button.bar = i, bar
        -- Blizzard's mixin methods the skin hooks.
        button.UpdateUsable = function(self)
            local usable = state.usable and state.usable[self.action]
            if usable == "mana" then self.icon:SetVertexColor(0.5, 0.5, 1) else self.icon:SetVertexColor(1, 1, 1) end
        end
        button.Update = function(self)
            self.icon:SetDesaturated(false)
            env.ActionButton_UpdateCooldown(self)
        end
        button.HasAction = function(self) return state.actions[self.action] ~= false end
        button:SetAttribute("useparent-actionpage", true)
        button.updates = 0
        env[prefix .. i] = button
    end
    bar.UpdateShownButtons = function(self) self.shownUpdates = (self.shownUpdates or 0) + 1 end
    return bar
end
nativeBar("MainActionBar", "ActionButton", 12, 45)
nativeBar("MultiBarBottomLeft", "MultiBarBottomLeftButton", 12, 45)
nativeBar("MultiBarBottomRight", "MultiBarBottomRightButton", 12, 45)
nativeBar("MultiBarRight", "MultiBarRightButton", 12, 45)
nativeBar("MultiBarLeft", "MultiBarLeftButton", 12, 45)
nativeBar("MultiBar5", "MultiBar5Button", 12, 45)
nativeBar("PetActionBar", "PetActionButton", 10, 30)
nativeBar("StanceBar", "StanceButton", 10, 30)
-- The micro menu and bag bar at Blizzard's bottom right; the vehicle bar; the status bars.
local microContainer = client.widget("Frame", "MicroMenuContainer", env.UIParent)
microContainer.width, microContainer.height = 300, 40
microContainer:SetPoint("BOTTOMRIGHT", env.UIParent, "BOTTOMRIGHT", 0, 0)
env.MicroMenuContainer = microContainer
local microButton = client.widget("Button", "CharacterMicroButton", microContainer)
microContainer.GetChildren = function() return microButton end
microContainer.BorderArt = microContainer:CreateTexture()
microButton.Background = microButton:CreateTexture()
local bagDivider = client.widget("Frame", nil, env.UIParent)local bagsBar = client.widget("Frame", "BagsBar", env.UIParent)
bagsBar.width, bagsBar.height = 200, 40
bagsBar:SetPoint("BOTTOMRIGHT", microContainer, "TOPRIGHT", 0, 4)
env.BagsBar = bagsBar
bagsBar.BorderArt = bagsBar:CreateTexture()
bagsBar.HorizontalDividersPool = { EnumerateActive = function() return pairs({ [bagDivider] = true }) end }
bagsBar.UpdateDividers = function() end
local backpack = client.widget("Button", "MainMenuBarBackpackButton", bagsBar)
env.MainMenuBarBackpackButton = backpack
backpack.NormalTexture, backpack.pushedTexture = backpack:CreateTexture(), backpack:CreateTexture()
backpack.highlightTexture, backpack.SlotHighlightTexture = backpack:CreateTexture(), backpack:CreateTexture()
backpack.icon, backpack.SquareMask = backpack:CreateTexture(), backpack:CreateTexture()
backpack.icon.mask = backpack.SquareMask
backpack.UpdateTextures = function(self)
    self.highlightTexture:SetAtlas("bag-highlight")
    self.highlightTexture:SetAlpha(0.4)
    self.SlotHighlightTexture:SetAtlas("bag-highlight")
end
backpack:UpdateTextures()
-- The shaman totem bar (BAR-15): Blizzard's, shown while it has totem slots.
local totemBar = client.widget("Frame", "MultiCastActionBarFrame", env.UIParent)
totemBar.width, totemBar.height, totemBar.numActiveSlots = 160, 38, 0
totemBar:SetPoint("BOTTOMLEFT", env.UIParent, "BOTTOMLEFT", 0, 0)
env.MultiCastActionBarFrame = totemBar
-- The loot roll windows' container (BAR-19): hidden until a roll starts.
local lootRolls = client.widget("Frame", "GroupLootContainer", env.UIParent)
lootRolls:Hide()
env.GroupLootContainer = lootRolls
-- The armor damage figure, with Edit Mode's wrapped anchor functions.
local armor = client.widget("Frame", "DurabilityFrame", env.UIParent)
armor.width, armor.height = 92, 75
armor.SetPointBase, armor.ClearAllPointsBase = armor.SetPoint, armor.ClearAllPoints
local editModeAnchors = 0
armor.SetPoint = function(self, ...)
    self:SetPointBase(...)
    editModeAnchors = editModeAnchors + 1
end
armor:SetPointBase("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, -260)
env.DurabilityFrame = armor
-- The picture of a vehicle's seats, in the same corner.
local seats = client.widget("Frame", "VehicleSeatIndicator", env.UIParent)
seats.width, seats.height = 128, 128
seats.SetPointBase, seats.ClearAllPointsBase = seats.SetPoint, seats.ClearAllPoints
seats.SetPoint = function(self, ...) self:SetPointBase(...) end
seats:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, -260)
env.VehicleSeatIndicator = seats
env.OverrideActionBar = client.widget("Frame", "OverrideActionBar", env.UIParent)
env.StatusTrackingBarManager = client.widget("Frame", "StatusTrackingBarManager", env.UIParent)
-- Forever: the bar containers are the manager's children (Blizzard_StatusTrackingBar).
env.MainStatusTrackingBarContainer = client.widget("Frame", "MainStatusTrackingBarContainer",
    env.StatusTrackingBarManager)
env.QuickKeybindFrame = client.widget("Frame", "QuickKeybindFrame", env.UIParent)
env.QuickKeybindFrame:Hide()
local leave = client.widget("Button", "MainMenuBarVehicleLeaveButton", env.MainActionBar)
leave.width, leave.height = 30, 30
env.MainMenuBarVehicleLeaveButton = leave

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
local engine, bars = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
for _, file in ipairs({ "Bars", "Buttons", "Hotkeys", "Status", "Menus", "LootRolls", "Durability", "Fade", "Core" }) do load("AuroBars/" .. file .. ".lua", "AuroBars", bars) end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
local function set(key, value)
    local ok, failure = engine:SetOption("AuroBars", key, value)
    assert(ok, failure)
end
local function regen()
    state.combat = false
    engine.events.scripts.OnEvent(engine.events, "PLAYER_REGEN_ENABLED")
end
local function near(a, b) return math.abs(a - b) < 0.001 end
local function header(key) return bars.list[key].header end
local function point(frame, i) return frame.points[i or 1] end
local main, one, two = env.MainActionBar, env.ActionButton1, env.ActionButton2

-- Off: Blizzard's bars as they are ------------------------------------------------------------------

assert(not engine:IsModuleEnabled("AuroBars"))
assert(one:GetParent() == env.MainActionBarButtonContainer1 and one.HotKey.text == "SHIFT-1")
-- First run: Blizzard's toggle for bar 6 (MultiBar5) turned it on.
assert(bars.db.seeded and bars.db.bars["6"].enabled and not bars.db.bars["7"].enabled)

-- On: Blizzard's buttons on AuroBars' bars ---------------------------------------------------------

assert(engine:SetModuleEnabled("AuroBars", true))
local bar1 = header("1")
assert(env.AuroBarsBar1 == bar1 and bar1.template == "SecureHandlerStateTemplate")
assert(one:GetParent() == bar1 and env.ActionButton12:GetParent() == bar1)
assert(env.MainActionBarButtonContainer1.mouse == false, "the empty slot left behind takes no clicks")
assert(engine.Cleaner:IsHidden("MainActionBar") and engine.Cleaner:IsHidden("PetActionBar"))
-- The grid: 40 px buttons (Blizzard's 45 scaled), 4 apart, left to right.
local SCALE = 40 / 45
assert(near(one.scale, SCALE) and point(one)[1] == "TOPLEFT" and point(one)[2] == bar1)
assert(near(point(two)[4], 44 / SCALE) and near(point(two)[5], 0))
assert(bar1.width == 12 * 40 + 11 * 4 and bar1.height == 40)
-- Fixed pages for bars 2 to 8 on AuroBars' bar frames, which the buttons read
-- as their parent ("useparent-actionpage"); bar 1 pages through its driver.
-- The buttons themselves get no page: setting one runs Blizzard's
-- UpdateAction as AuroBars' code and taints Blizzard's bar.
assert(header("2").attributes.actionpage == 6 and header("4").attributes.actionpage == 3)
assert(header("6").attributes.actionpage == 13)
assert(env.MultiBarBottomLeftButton1.attributes.actionpage == nil and env.MultiBarRightButton3.attributes.actionpage == nil)
assert(bar1.attributes.actionpage == 1, "bar 1 starts on the page Blizzard's main bar shows")
assert(main.shownUpdates == nil, "AuroBars never runs Blizzard's UpdateShownButtons")
assert(bar1.drivers.page == bars.PAGE_DRIVER and bar1.attributes["_onstate-page"] == bars.PAGE_SNIPPET)
-- BAR-18: the defaults build Blizzard's driver; each option changes it.
assert(bars:PageDriver() == bars.PAGE_DRIVER)
local pageCfg = { pagePossess = true, pageArrows = false, pageStance = true, pageAlt = 2, pageCtrl = 0,
    pageShift = 5, pageCustom = "" }
assert(bars:PageDriver(pageCfg) == bars.PAGE_PARTS.possess .. "[mod:alt]2;[mod:shift]5;" .. bars.PAGE_PARTS.stance .. "1")
pageCfg.pagePossess, pageCfg.pageStance, pageCfg.pageAlt, pageCfg.pageShift = false, false, 0, 0
assert(bars:PageDriver(pageCfg) == "1")
pageCfg.pageCustom = "[combat]3;1"
assert(bars:PageDriver(pageCfg) == "[combat]3;1")
assert(bar1.attributes["auro-buttons"] == 12 and bar1:GetFrameRef("button12") == env.ActionButton12)

-- Bar 1's page snippet, run as the secure handler would.
local function page(newstate, clientEnv)
    local snippetEnv = setmetatable({ self = bar1, newstate = newstate, tonumber = tonumber },
        { __index = clientEnv or {} })
    local chunk = assert(client.compile(bars.PAGE_SNIPPET, "page", snippetEnv))
    chunk()
end
-- The page goes on the bar (and its spare frame); each button gets a poke
-- so it recomputes its action from its parent, in the secure handler.
page("2")
assert(bar1.attributes.actionpage == 2 and bar1.attributes["auro-page"] == 2)
assert(one.attributes["auro-page"] == 2 and env.ActionButton12.attributes["auro-page"] == 2)
assert(one.attributes.actionpage == nil and bar1:GetFrameRef("spare").attributes.actionpage == 2)
-- The snippet reaches the spare frame in combat, where the game only allows
-- protected frames, even when no button waits on it.
assert(client.lockdown:IsProtected(bar1:GetFrameRef("spare")), "bar 1's spare frame is not secure")
page("7")
assert(bar1.attributes.actionpage == 7, "a stance or form page")
page("possess", { HasBonusActionBar = function() return true end, GetBonusBarIndex = function() return 11 end })
assert(bar1.attributes.actionpage == 11)
page("possess", { HasVehicleActionBar = function() return true end, GetVehicleBarIndex = function() return 12 end })
assert(bar1.attributes.actionpage == 12)
page("possess", {})
assert(bar1.attributes.actionpage == 1, "nothing to possess: page 1")
-- A paging option rebuilds the driver (out of combat).
set("bars.1.pageAlt", 3)
assert(bar1.drivers.page:find("[mod:alt]3;", 1, true))
set("bars.1.pageAlt", 0)
assert(bar1.drivers.page == bars.PAGE_DRIVER)
-- The same page again (as on the driver's first run, from AuroBars' own code) leaves the buttons alone.
one.attributes["auro-page"] = nil
page("1")
assert(one.attributes["auro-page"] == nil)

-- The Aurochs layout: bars 1 to 3 stacked at the bottom, then bar 6, stance and pet.
local function at(key) return (bars.db.bars[key] or bars.db[key]).position end
assert(at("1").point == "BOTTOM" and at("1").y == 12 and point(bar1)[1] == "BOTTOM" and point(bar1)[5] == 12)
assert(at("2").y == 12 + 46 and at("3").y == 12 + 92 and at("6").y == 12 + 138)
assert(at("stance").y == 12 + 184 and at("pet").y == 12 + 184 + 36, "pet and stance are 30 high")
assert(near(engine.Layout:GetBottomStack(), 12 + 184 + 36 + 30), "the stack top for AuroFrames")
-- Bars 4 and 5: columns at the right edge.
assert(at("4").point == "BOTTOMRIGHT" and at("4").x == -4 and at("5").x == -48)
assert(at("4").y == bars:CornerTop() and at("5").y == at("4").y, "on the menus in the corner")
assert(header("4").width == 40 and header("4").height == 12 * 40 + 11 * 4)
assert(point(env.MultiBarRightButton2)[1] == "TOPLEFT" and near(point(env.MultiBarRightButton2)[5], -44 / SCALE))
-- The vehicle exit beside bar 1, on the left.
assert(leave:GetParent() == header("vehicle") and near(at("vehicle").x, -(524 / 2 + 4 + 18)))
-- Stance: three forms take room.
assert(header("stance").width == 3 * 30 + 2 * 4)

-- Blizzard Classic and Modern: Blizzard's fixed spots, still unmoved; Aurochs brings the stack back.
-- They also reskin (L4): Blizzard's button art and bar shape, and Blizzard's bar art drawn on AuroBars' frames.
env.UnitFactionGroup = function() return "Horde" end
local function settingOf(key)
    for _, setting in ipairs(engine.modules.AuroBars.options.settings) do
        if setting.key == key then return setting end
    end
end
local function isOff(setting) return setting.disabled == true or (type(setting.disabled) == "function" and setting.disabled()) end
local savedSize = bars.db.bars["1"].size
assert(bars:SkinMode() == "flat" and bars.ArtFrames == nil and bars.Style == nil, "no bar art at all")
for _, name in ipairs({ "classic", "modern" }) do
    assert(engine.Layout:ApplyLayout(name))
    assert(at("1").point == "BOTTOMRIGHT" and at("1").relPoint == "BOTTOM" and at("1").x == -39 and at("1").y == 2)
    assert(point(bar1)[1] == "BOTTOMRIGHT" and point(bar1)[3] == "BOTTOM" and point(bar1)[5] == 2)
    assert(at("2").point == "BOTTOMLEFT" and at("2").x == -601 and at("2").y == 88 and at("3").point == "BOTTOMRIGHT" and at("3").x == 591)
    assert(at("stance").x == -601 and at("pet").x == -39, "the rows above share bar 1's and the status bars' edges")
    assert(at("4").point == "RIGHT" and at("4").x == -5 and at("5").x == -55)
    -- Game icons and flat bags share bar 1's line: from its right edge, a gap
    -- away, to the row's right edge (591), level with bar 1's buttons.
    set("menuMatch", true)
    local menuSize, menuGap = bars:MenuButtonSize()
    assert(at("micro").relPoint == "BOTTOM" and at("micro").point == "BOTTOMLEFT" and at("micro").x == -39 + menuGap - 2)
    assert(at("bags").point == "BOTTOMRIGHT" and at("bags").x == 591 + 2 and at("micro").y == at("bags").y)
    assert(menuSize <= bars:ButtonSize("1"))
    -- Bar 1's buttons too large for the line: the menus' buttons shrink to fit it.
    bars.db.bars["1"].size = 64
    bars:ApplyNow()
    bars:ApplyNow()
    local fitted = bars:MenuButtonSize()
    local micro, bags = bars.menus.micro.frame, bars.menus.bags.frame
    assert(fitted < 64 and fitted > 0, "fitted " .. tostring(fitted))
    assert(at("micro").x + 2 + micro:GetWidth() <= at("bags").x - 2 - bags:GetWidth(), "the menus do not overlap")
    bars.db.bars["1"].size = savedSize
    bars:ApplyNow()
    set("menuMatch", false)
    -- Blizzard's look keeps Blizzard's spots.
    set("micro.look", "blizzard")
    set("bags.look", "blizzard")
    assert(at("micro").x == -34.5 and at("bags").point == "BOTTOMLEFT" and at("bags").x == 274.5)
    set("micro.look", "icons")
    set("bags.look", "flat")
    assert(not bars.db.bars["1"].moved and not bars.db.bars["2"].moved and not bars.db.micro.moved)
    assert(near(engine.Layout:GetBottomStack(), 137 + 30), "the stance bar on top of bar 2")
    -- Blizzard's shape: 12 buttons of 45 with 2 between; bars 4 and 5 as columns; the player's own sizes stay saved.
    assert(header("1").width == 562 and header("1").height == 45, "Blizzard's 562 wide main bar")
    assert(header("2").width == 562 and header("4").width == 45 and header("4").height == 12 * 45 + 11 * 2)
    assert(header("stance").width == 3 * 30 + 2 * 2)
    assert(near(point(two)[4], 47 / (45 / bars.list["1"].nativeSize)))
    assert(bars.db.bars["1"].size == savedSize)
    -- Blizzard's places and sizes, but AuroUI's flat buttons.
    assert(bars:SkinMode() == "flat" and bars:SkinInfo(one).mode == "flat" and one.NormalTexture.alpha == 0)
    -- The shape settings are off, with the reason; the rest stay.
    for _, key in ipairs({ "bars.1.size", "bars.1.rows", "bars.1.padding", "bars.1.scale", "bars.4.rows", "buttonSize" }) do
        local setting = settingOf(key)
        assert(isOff(setting), key)
        local reason = setting.disabledReason
        if type(reason) == "function" then reason = reason() end
        assert(reason:find("pick Aurochs"), key)
    end
    assert(not isOff(settingOf("bars.1.show")) and not isOff(settingOf("bars.1.enabled")))
end
assert(engine.Layout:ApplyLayout("aurochs"))
assert(bars:SkinMode() == "flat" and bars:SkinInfo(one).mode == "flat" and one.NormalTexture.alpha == 0)
assert(header("1").width == 12 * 40 + 11 * 4 and header("4").width == 40, "the flat shape comes back")
assert(not isOff(settingOf("bars.1.size")) and not isOff(settingOf("buttonSize")))
assert(at("1").point == "BOTTOM" and at("1").relPoint == nil and at("1").y == 12 and point(bar1)[5] == 12)
assert(at("2").y == 12 + 46 and at("4").x == -4 and at("micro").point == "BOTTOMRIGHT")
assert(not bars.db.bars["1"].moved and not bars.db.micro.moved)
assert(near(engine.Layout:GetBottomStack(), 12 + 184 + 36 + 30))

-- Visibility drivers.
assert(bar1.drivers.visibility == "[petbattle]hide;show")
assert(header("pet").drivers.visibility == "[petbattle]hide;[novehicleui,@pet,exists,nopossessbar]show;hide")
-- Every driver ends in a rule that applies when nothing else does (a missing one never showed the stance bar).
assert(header("stance").drivers.visibility == "[petbattle]hide;[vehicleui][overridebar][possessbar]hide;show")
for key, bar in pairs(bars.list) do
    local driver = bar.drivers.visibility
    assert(not driver or driver == "hide" or driver:match(";show$") or driver:match(";hide$"), key)
end
set("bars.1.show", "combat")
assert(bar1.drivers.visibility == "[petbattle]hide;[nocombat]hide;show")
set("bars.1.show", "custom")
set("bars.1.showCondition", "[mod:shift]show;hide")
assert(bar1.drivers.visibility == "[petbattle]hide;[mod:shift]show;hide;show")
set("bars.1.show", "always")
set("bars.2.hideVehicle", true)
assert(header("2").drivers.visibility == "[petbattle]hide;[vehicleui][overridebar]hide;show")
set("bars.2.show", "hidden")
assert(header("2").drivers.visibility == "hide")
set("bars.2.show", "always")
-- No forms: the stance bar hides.
state.forms = 0
for _, frame in ipairs(created) do
    if frame.events.UPDATE_SHAPESHIFT_FORMS and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, "UPDATE_SHAPESHIFT_FORMS") end
end
assert(header("stance").drivers.visibility == "hide" and at("pet").y == 12 + 184, "pet drops into the stance slot")
state.forms = 3
bars:ApplyNow()

-- Per-bar layout.
set("bars.1.buttons", 6)
assert(env.ActionButton7:GetParent() ~= bar1 and not env.ActionButton7:IsVisible() and bar1.width == 6 * 40 + 5 * 4)
set("bars.1.rows", 2)
assert(bar1.width == 3 * 40 + 2 * 4 and bar1.height == 2 * 40 + 4)
assert(point(env.ActionButton4)[1] == "TOPLEFT" and near(point(env.ActionButton4)[5], -44 / SCALE), "second row")
set("bars.1.growV", "UP")
assert(point(env.ActionButton4)[1] == "BOTTOMLEFT" and near(point(env.ActionButton4)[5], 44 / SCALE))
set("bars.1.growV", "DOWN")
set("bars.1.rows", 1)
set("bars.1.buttons", 12)
assert(env.ActionButton7:GetParent() == bar1)
-- Shared size: every bar left at 0 follows, and the stack follows the sizes.
set("buttonSize", 44)
assert(near(one.scale, 44 / 45) and at("2").y == 12 + 50 and at("3").y == 12 + 100)
set("bars.2.size", 30)
assert(at("3").y == 12 + 44 + 6 + 30 + 6)
set("bars.2.size", 0)
set("bars.3.scale", 1.5)
assert(header("3").height == 66)
set("bars.3.scale", 1)
set("buttonSize", 40)

-- A bar moved in the layout editor stays put; the others close the gap.
assert(engine.Layout:SetUnlocked(true))
local entry = engine.Layout:GetEntry("AuroBars:bar2")
assert(entry and entry.spec.label == "Bar 2" and entry.spec.isActive())
assert(engine.Layout:SetOffset(entry, "x", 30))
assert(engine.Layout:SetUnlocked(false))
assert(bars.db.bars["2"].moved and at("2").x == 30)
assert(at("3").y == 12 + 46, "bar 3 takes bar 2's row")
set("buttonSize", 44)
assert(at("2").x == 30 and at("2").y == 58, "a moved bar keeps its spot")
set("buttonSize", 40)
assert(engine.Layout:Reset("AuroBars"))
assert(not bars.db.bars["2"].moved and at("2").x == 0 and at("2").y == 58 and at("3").y == 104)
-- A turned-off bar leaves the stack and goes back to Blizzard (parked).
set("bars.3.enabled", false)
local bottomRight = env.MultiBarBottomRightButton1
assert(bottomRight:GetParent() == env.MultiBarBottomRightButtonContainer1)
assert(at("6").y == 12 + 92 and not engine.Layout:GetEntry("AuroBars:bar3").spec.isActive())
set("bars.3.enabled", true)
assert(bottomRight:GetParent() == header("3") and header("3").attributes.actionpage == 5)
-- Bars the client lacks are not offered.
assert(not bars:Available("7") and not bars:IsShownBar("7"))

-- Blizzard re-anchors a button (a layout pass): AuroBars lays it out again after combat.
state.combat = true
two:ClearAllPoints()
two:SetPoint("CENTER", env.MainActionBarButtonContainer2, "CENTER", 0, 0)
assert(point(two)[2] ~= bar1)
regen()
assert(point(two)[2] == bar1 and near(point(two)[4], 44 / SCALE))

-- Changes in combat wait.
state.combat = true
set("bars.1.buttons", 4)
assert(bar1.width == 524, "waits for combat to end")
regen()
assert(bar1.width == 4 * 40 + 3 * 4)
set("bars.1.buttons", 12)

-- Short hotkeys on Blizzard's buttons.
assert(one.HotKey.text == "S1")
one.HotKey:SetText("CTRL-Seite Auf")
assert(one.HotKey.text == "CPU")
set("shortHotkeys", false)
assert(one.HotKey.text == "CTRL-Seite Auf")
set("shortHotkeys", true)
assert(one.HotKey.text == "CPU")

-- Press and hold casting: Blizzard's own option.
local hold
for _, setting in ipairs(engine.modules.AuroBars.options.settings) do
    if setting.label == "Press and hold casting" then hold = setting end
end
assert(hold.get() == false)
hold.set(true)
assert(state.hold == "1" and hold.get() == true)

-- Buttons ------------------------------------------------------------------------------------------

local icon, hotkey = one.icon, one.HotKey
-- The flat skin: Blizzard's frame art hidden, a square cropped icon inside a 1 px border.
assert(bars:IsSkinned(one) and bars:SkinInfo(one).mode == "flat" and bars:SkinInfo(one).key == "1")
assert(one.NormalTexture.alpha == 0 and one.SlotArt.alpha == 0 and one.SlotBackground.alpha == 0 and one.Border.alpha == 0)
assert(icon.mask == nil and icon.texCoord and icon.points[1][1] == "TOPLEFT", "no round mask, cropped, inset")
assert(one.highlightTexture.colorTexture and one.checkedTexture.colorTexture and one.cooldown.allPoints == icon)
assert(point(hotkey)[1] == "TOPRIGHT" and hotkey.justify == "RIGHT")
assert(not bars:IsSkinned(leave), "the vehicle exit keeps Blizzard's look")
-- Text sizes are UI units: the button is scaled to 40 / 45, so the font is 11 / that.
assert(hotkey.font and near(hotkey.font[2], 11 / SCALE) and near(one.Count.font[2], 12 / SCALE))
set("hotkeySize", 14)
assert(near(hotkey.font[2], 14 / SCALE))
set("hotkeySize", 11)
-- Pet and stance buttons share the skin.
assert(bars:IsSkinned(env.PetActionButton1) and bars:IsSkinned(env.StanceButton1))

-- Equipped items: the flat border turns green; Blizzard's ring stays hidden.
local borderColors = {}
local realBorder = engine.Skin.SetBorderColor
engine.Skin.SetBorderColor = function(self, frame, r, g, b, a)
    borderColors[frame] = r and { r, g, b, a } or nil
    return realBorder(self, frame, r, g, b, a)
end
one.Border:Show()
assert(one.Border.alpha == 0 and borderColors[one] and borderColors[one][2] == 1 and borderColors[one][1] == 0)
set("equippedBorder", false)
assert(borderColors[one] == nil, "the palette's border")
set("equippedBorder", true)
assert(borderColors[one][2] == 1)
one.Border:Hide()
assert(borderColors[one] == nil)
engine.Skin.SetBorderColor = realBorder

-- Range: the icon turns red, the hotkey keeps its color; back in range, Blizzard's own icon color.
state.usable = { [1] = "mana" }
one:UpdateUsable()
assert(icon.vertexColor[3] == 1 and icon.vertexColor[1] == 0.5, "out of power stays Blizzard's blue")
env.ActionButton_UpdateRangeIndicator(one, true, false)
assert(bars:IsOutOfRange(one) and icon.vertexColor[1] > 0.8 and icon.vertexColor[2] < 0.2)
assert(hotkey.vertexColor[1] == 0.6, "Icon tint: the hotkey keeps its color")
one:UpdateUsable()
assert(icon.vertexColor[1] > 0.8, "still out of range after a usable update")
env.ActionButton_UpdateRangeIndicator(one, true, true)
assert(not bars:IsOutOfRange(one) and icon.vertexColor[1] == 0.5 and icon.vertexColor[3] == 1)
set("rangeTint", "hotkey")
env.ActionButton_UpdateRangeIndicator(one, true, false)
assert(icon.vertexColor[1] == 0.5 and hotkey.vertexColor[1] == 1, "Hotkey tint: Blizzard's way")
env.ActionButton_UpdateRangeIndicator(one, true, true)
set("rangeTint", "icon")
-- Restricted range values are left alone, never compared.
env.ActionButton_UpdateRangeIndicator(one, secret, secret)
assert(#state.errors == 0 and not bars:IsOutOfRange(one))
state.usable = nil
one:UpdateUsable()

-- The unbound range dot is hidden; hotkeys can be turned off.
local twelve = env.ActionButton12
twelve.HotKey:SetText(env.RANGE_INDICATOR)
env.ActionButton_UpdateRangeIndicator(twelve, true, true)
assert(twelve.HotKey.alpha == 0)
twelve.HotKey:SetText("SHIFT-12")
env.ActionButton_UpdateRangeIndicator(twelve, true, true)
assert(twelve.HotKey.alpha == 1)
set("showHotkeys", false)
assert(hotkey.alpha == 0)
set("showHotkeys", true)
assert(hotkey.alpha == 1)
set("showMacroNames", false)
assert(one.Name.alpha == 0)
set("showMacroNames", true)
assert(one.Name.alpha == 1)

-- Long cooldowns grey the icon; the global cooldown and short ones do not.
state.cooldowns[1] = { startTime = 99, duration = 1.5, isOnGCD = true }
one:Update()
assert(not icon.desaturated)
state.cooldowns[1] = { startTime = 99, duration = 30 }
one:Update()
assert(icon.desaturated and bars:IsDesaturated(one), "a 30 s cooldown")
-- Blizzard's Update clears it; the hook puts it back while the cooldown runs.
one:Update()
assert(icon.desaturated)
state.cooldowns[1] = { startTime = 0, duration = 0 }
one.cooldown.scripts.OnCooldownDone(one.cooldown)
assert(not icon.desaturated and not bars:IsDesaturated(one))
-- Restricted cooldown values: unknown, the icon is left as it is.
state.cooldowns[1] = { startTime = secret, duration = secret }
one:Update()
assert(not icon.desaturated and #state.errors == 0)
state.cooldowns[1] = { startTime = 99, duration = 30 }
set("desaturate", false)
one:Update()
assert(not icon.desaturated)
set("desaturate", true)
state.cooldowns[1] = nil
one:Update()

-- Cooldown numbers: Blizzard's setting, or always shown or hidden.
state.cvarHide = true
env.ActionButton_UpdateCooldownNumberHidden(one)
assert(one.cooldown.hideNumbers == true)
set("cooldownNumbers", "show")
assert(one.cooldown.hideNumbers == false)
env.ActionButton_UpdateCooldownNumberHidden(one)
assert(one.cooldown.hideNumbers == false, "the CVar does not win over the setting")
set("cooldownNumbers", "blizzard")
assert(one.cooldown.hideNumbers == true)
state.cvarHide = nil

-- Empty buttons: shown (Blizzard's showgrid, AuroBars' own bit) at the bar's opacity.
state.actions[5] = false
local five = env.ActionButton5
five:Update()
assert(near(five.alpha, 0.35) and one.alpha == 1, "bar 1's own 35 %")
assert(five.attributes.showgrid == 1024 and five:IsShown(), "AuroBars shows the empty button itself")
assert(main.shownUpdates == nil, "and never runs Blizzard's UpdateShownButtons (it taints the bar)")
local bl5 = env.MultiBarBottomLeftButton5
state.actions[5] = false
bl5:Update()
assert(near(bl5.alpha, 0.5), "the shared 50 %")
-- Something on the cursor: every empty button shows fully.
state.cursor = "spell"
bars:RefreshEmpty()
assert(five.alpha == 1 and bl5.alpha == 1)
state.cursor = nil
bars:RefreshEmpty()
assert(near(five.alpha, 0.35))
-- 0 hides them as Blizzard does: AuroBars' bit comes off, Blizzard's own stay.
five.attributes.showgrid = 1024 + 2
set("bars.1.emptyAlpha", 0)
assert(five.attributes.showgrid == 2 and five.alpha == 1, "Blizzard hides and shows them")
set("bars.1.emptyAlpha", 35)
assert(five.attributes.showgrid == 1026)
-- The Aurochs theme: a faint bull behind empty buttons, gone under a spell.
local function slotArt(button)
    local art = bars:SkinInfo(button).slotArt
    return art and not art.hidden and art.texture == engine.Theme.SLOT
end
assert(engine.Appearance:Set(nil, "theme", "flat") and not slotArt(five), "none in Flat")
assert(engine.Appearance:Set(nil, "theme", "aurochs"))
assert(slotArt(five) and not slotArt(one), "the empty button only")
assert(near(bars:SkinInfo(five).slotArt.alpha, engine.Theme.SLOT_ALPHA))
assert(engine.Appearance:Set(nil, "slotArt", false) and not slotArt(five), "the switch")
assert(engine.Appearance:Set(nil, "slotArt", true) and slotArt(five))
state.actions[5] = nil
five:Update()
assert(not slotArt(five), "a spell covers it")
assert(engine.Appearance:Set(nil, "theme", "flat"))
five.attributes.showgrid = 1024

-- Blizzard's style: its art back, the fonts and settings kept.
set("skin", "blizzard")
assert(bars:SkinInfo(one).mode == "blizzard" and one.NormalTexture.alpha == 1 and icon.mask == one.IconMask)
assert(one.highlightTexture.atlas == "UI-HUD-ActionBar-IconFrame-highlightTexture" and one.checkedTexture.blend == "ADD")
assert(point(one.cooldown)[1] == "CENTER" and point(hotkey)[1] == "TOPRIGHT" and near(point(hotkey)[4], -4))
assert(near(hotkey.font[2], 11 / SCALE))
one.Border:Show()
assert(one.Border.alpha == 1, "Blizzard's own green ring")
one.Border:Hide()
-- Masque: offered only while it is loaded; without it the flat skin is used.
assert(not engine:SetOption("AuroBars", "skin", "masque"), "not offered without Masque")
bars.db.skin = "masque" -- saved while Masque was loaded
bars:ApplyNow()
assert(bars:SkinMode() == "flat" and bars:SkinInfo(one).mode == "flat")
local masqueButtons = {}
state.masque = { Group = function(_, addon, label)
    return { label = label, AddButton = function(self, button) masqueButtons[button] = self.label end,
        RemoveButton = function(_, button) masqueButtons[button] = nil end }
end }
bars:ApplyNow()
assert(bars:SkinInfo(one).mode == "masque" and masqueButtons[one] == "Bar 1" and masqueButtons[env.PetActionButton1] == "Pet bar")
assert(one.NormalTexture.alpha == 1 and bars:SkinInfo(one).fonts == nil, "Masque owns the look")
set("skin", "flat")
assert(masqueButtons[one] == nil and bars:SkinInfo(one).mode == "flat" and one.NormalTexture.alpha == 0)
state.masque = nil

-- Blizzard's extra buttons get the style too; they stay where Blizzard puts them.
local extraButton = client.widget("CheckButton", "ExtraActionButton1", env.UIParent)
extraButton.icon = client.widget("Texture", nil, extraButton)
extraButton.style = client.widget("Texture", nil, extraButton)
env.ExtraActionButton1 = extraButton
bars:ApplyNow()
assert(bars:IsSkinned(extraButton) and extraButton.style.alpha == 0 and extraButton:GetParent() == env.UIParent)
set("skinExtra", false)
assert(not bars:IsSkinned(extraButton) and extraButton.style.alpha == 1)
set("skinExtra", true)
-- A turned-off bar goes back to Blizzard with Blizzard's look.
set("bars.3.enabled", false)
assert(not bars:IsSkinned(bottomRight) and bottomRight.NormalTexture.alpha == 1)
set("bars.3.enabled", true)
assert(bars:IsSkinned(bottomRight))

-- Step 3 ---------------------------------------------------------------------------------------------

-- The engine's readers.
local Progress = engine.Progress
assert(Progress:XP() == nil, "experience turned off")
state.xpOff = false
local xpData = Progress:XP()
assert(xpData.current == 500 and xpData.max == 2000 and xpData.rested == 300 and xpData.level == 20)
assert(Progress:Format(xpData, "both") == "500 / 2000 (25.0%)" and Progress:Format(xpData, "remaining") == "1500 to go")
assert(Progress:Reputation() == nil, "no watched faction")
state.watched = "Darnassus"
local rep = Progress:Reputation()
assert(rep.name == "Darnassus" and rep.current == 1500 and rep.max == 6000 and rep.standing == "Friendly")
-- Renown, friendships and rewards past the top keep their progress elsewhere.
do
    local api = env.C_Reputation
    local renown = { renownLevel = 4, renownReputationEarned = 700, renownLevelThreshold = 2500 }
    local maxed, paragon = false, nil
    env.RENOWN_LEVEL_LABEL = "Renown %d"
    api.IsMajorFaction = function(id) return id == 69 end
    env.C_MajorFactions = { GetMajorFactionData = function() return renown end,
        HasMaximumRenown = function() return maxed end }
    rep = Progress:Reputation()
    assert(rep.current == 700 and rep.max == 2500 and rep.standing == "Renown 4" and rep.color[3] == 0.9, "renown")
    maxed = true
    rep = Progress:Reputation()
    assert(rep.current == 1 and rep.max == 1, "top renown: a full bar")
    api.IsFactionParagonForCurrentPlayer = function() return paragon ~= nil end
    api.GetFactionParagonInfo = function() return paragon[1], 10000, 5, paragon[2] end
    paragon = { 23000, false }
    rep = Progress:Reputation()
    assert(rep.current == 3000 and rep.max == 10000 and rep.standing == "Renown 4", "past the top")
    paragon = { 23000, true }
    assert(Progress:Reputation().current == 10000, "a reward waits: full")
    paragon = { secret, false }
    assert(Progress:Reputation().max == 1, "an unreadable reward falls back to renown")
    paragon = nil
    api.IsMajorFaction = nil
    local friend = { friendshipFactionID = 8, standing = 5200, reactionThreshold = 4200, nextThreshold = 8400,
        reaction = "Buddy" }
    env.C_GossipInfo = { GetFriendshipReputation = function() return friend end }
    rep = Progress:Reputation()
    assert(rep.current == 1000 and rep.max == 4200 and rep.standing == "Buddy", "a friendship")
    friend.nextThreshold = nil
    assert(Progress:Reputation().max == 1, "best friends: a full bar")
    friend.friendshipFactionID = 0
    rep = Progress:Reputation()
    assert(rep.current == 1500 and rep.max == 6000 and rep.standing == "Friendly", "an ordinary faction")
    api.IsFactionParagonForCurrentPlayer, api.GetFactionParagonInfo = nil, nil
    env.C_MajorFactions, env.C_GossipInfo, env.RENOWN_LEVEL_LABEL = nil, nil, nil
end
assert(Progress:Honor() and Progress:Honor().level == 3)
assert(Progress:FactionFromMessage("Reputation with Stormwind increased by 1,250.") == "Stormwind")
assert(Progress:FactionFromMessage(secret) == nil and Progress:FactionFromMessage("You died.") == nil)
state.xp = secret
assert(Progress:XP() == nil, "restricted experience reads as nothing")
state.xp = 500

-- The progress bars, on by default above the stack in Aurochs (they step aside while the
-- Info Panel shows its own). Panel off here, so experience and reputation sit above the
-- stack (honor waits for the level cap).
assert(bars.db.status.enabled and bars.db.status.placement == nil)
assert(not engine.Layout:IsBlizzard() and not engine.Layout:GetShared("panelProgress"))
local function fire(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end
fire("PLAYER_XP_UPDATE")
regen()
local status = env.AuroBarsStatus
local shownStatus = bars:VisibleStatus()
assert(#shownStatus == 2 and shownStatus[1] == "xp" and shownStatus[2] == "reputation")
-- Every row's fill is anchored to its row, not only experience's (which also has rested and quest bands).
for _, kind in ipairs(shownStatus) do
    assert(#bars.StatusRows()[kind].bar.points == 2, kind .. "'s fill has a size")
end
assert(status:IsShown() and status.width == 524 and status.height == 10 + 2 + 10, "bar 1's width, two rows")
assert(at("status").y == 12 + 184 + 36 + 30 + 6, "above the pet bar")
assert(near(engine.Layout:GetBottomStack(), 12 + 184 + 36 + 30 + 6 + 22), "AuroFrames sits above them")
assert(engine.Cleaner:IsHidden("StatusTrackingBarManager"))
-- The containers stay on the manager: Blizzard calls GetParent():CheckForLayoutChange() on them.
assert(env.MainStatusTrackingBarContainer:GetParent() == env.StatusTrackingBarManager, "containers are not parked")
assert(not env.MainStatusTrackingBarContainer:IsVisible(), "hidden with the manager")
-- New experience redraws without a layout pass; text shows on mouseover.
state.xp = 1000
fire("PLAYER_XP_UPDATE")
assert(#state.errors == 0, tostring(state.errors[1]))
-- BAR-17: earned experience in purple, or the class color.
local xpBar = bars.StatusRows().xp.bar
assert(near(xpBar.barColor[1], 0.58), "purple by default")
env.RAID_CLASS_COLORS = env.RAID_CLASS_COLORS or { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
set("status.classColor", true)
assert(near(xpBar.barColor[1], 0.25) and near(xpBar.barColor[3], 0.92), "the class color")
set("status.classColor", false)
assert(near(xpBar.barColor[1], 0.58))
set("status.text", "always")
set("status.format", "percent")
set("status.text", "hover")
-- Off: nothing of AuroBars shows, and Blizzard's bars stay parked: at the screen's bottom centre
-- they would sit over bar 1 while AuroBars holds the bars.
set("status.enabled", false)
assert(not status:IsShown() and engine.Cleaner:IsHidden("StatusTrackingBarManager"))
assert(env.MainStatusTrackingBarContainer:GetParent() == env.StatusTrackingBarManager, "still on the manager")
assert(near(engine.Layout:GetBottomStack(), 12 + 184 + 36 + 30))
set("status.enabled", true)
-- Watching the faction last gained.
set("status.autoWatch", true)
fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind increased by 250.")
assert(state.watched == "Stormwind")
set("status.autoWatch", false)
fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Darnassus increased by 250.")
assert(state.watched == "Stormwind")
-- At the level cap: no experience bar, honor instead.
state.level = 60
fire("PLAYER_LEVEL_UP")
regen()
shownStatus = bars:VisibleStatus()
assert(#shownStatus == 2 and shownStatus[1] == "reputation" and shownStatus[2] == "honor")
state.level = 20
fire("PLAYER_LEVEL_UP")
regen()
-- The Info Panel showing progress bars of its own: these step aside, and their settings
-- point there. The panel's bars gone: back above the stack.
set("status.autoWatch", true)
engine.Layout:Publish("AuroPanel", "panelProgress", true)
regen()
assert(not status:IsShown() and #bars:VisibleStatus() == 0, "the panel shows them")
assert(near(engine.Layout:GetBottomStack(), 12 + 184 + 36 + 30), "no room taken above the bars")
assert(engine.Cleaner:IsHidden("StatusTrackingBarManager"), "Blizzard's stay hidden")
fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Darnassus increased by 250.")
assert(state.watched == "Stormwind", "the panel follows reputation, not AuroBars")
local statusToggle
for _, entry in ipairs(engine.modules.AuroBars.options.settings) do
    if entry.key == "status.enabled" then statusToggle = entry end
end
assert(statusToggle.disabled() and statusToggle.disabledReason:find("Info Panel"), "its settings point to the panel")
engine.Layout:Publish("AuroPanel", "panelProgress", nil)
assert(not statusToggle.disabled())
set("status.autoWatch", false)
regen()
assert(status:IsShown() and at("status").y == 12 + 184 + 36 + 30 + 6, "back in the stack")

-- The micro menu and bag bar: in AuroBars' holders at the Aurochs corner, movable. The
-- bag bar at 0.6 at the bottom right, the micro menu 13 above it. Placement is
-- checked with Blizzard's look; the game icons and squares come after.
local micro, bagHolder = env.AuroBarsMicroMenu, env.AuroBarsBagBar
assert(bars.db.micro.look == "icons" and bars.db.bags.look == "flat", "game icons and flat bags by default")
set("micro.look", "blizzard")
set("bags.look", "blizzard")
assert(microContainer:GetParent() == micro and bagsBar:GetParent() == bagHolder)
assert(bars.db.bags.position.point == "BOTTOMRIGHT" and bars.db.bags.position.x == -2 and bars.db.bags.position.y == 22)
assert(near(bagHolder.height, 40 * 0.6 + 4) and near(bars.db.micro.position.y, 22 + 40 * 0.6 + 4 + 13))
assert(micro.width == 304 and micro.height == 44 and bars.db.micro.position.point == "BOTTOMRIGHT")
assert(engine.Layout:GetEntry("AuroBars:micro").spec.isActive())
set("bags.scale", 1)
assert(bagsBar.scale == 1 and near(bars.db.micro.position.y, 22 + 44 + 13) and bars.db.bags.position.y == 22)
set("bags.scale", 0.6)
set("micro.scale", 0.5)
assert(microContainer.scale == 0.5 and micro.width == 154 and bars.db.bags.position.y == 22)
set("micro.scale", 1)
-- A vehicle: Blizzard takes the micro menu onto its bar and AuroBars leaves it there.
microContainer:SetParent(env.OverrideActionBar)
bars:ApplyNow()
assert(microContainer:GetParent() == env.OverrideActionBar)
microContainer:SetParent(env.UIParent)
regen()
assert(microContainer:GetParent() == micro, "back after the vehicle")
-- Off: Blizzard's place.
set("bags.enabled", false)
assert(bagsBar:GetParent() == env.UIParent and point(bagsBar)[2] == microContainer and not bagHolder:IsShown())
set("bags.enabled", true)
assert(bagsBar:GetParent() == bagHolder)
-- Classic and Modern: the bag bar at Blizzard's scale (the saved 0.6 stays for Aurochs),
-- and the status bars on in Blizzard's place and size: 1192 wide flat rows from bar 1's left edge.
set("status.enabled", false)
assert(engine.Layout:ApplyLayout("modern"))
assert(bagsBar.scale == 1 and bars.db.bags.scale == 0.6 and near(bagHolder.height, 40 + 4))
assert(status:IsShown() and status.width == 1192 and status.height == 17 + 17 - 1, "two of Blizzard's containers")
assert(at("status").point == "BOTTOMLEFT" and at("status").x == -601 and at("status").y == 51)
assert(engine.Cleaner:IsHidden("StatusTrackingBarManager"))
local xpRow, repRow = bars:StatusRows().xp, bars:StatusRows().reputation
assert(xpRow.look == nil and xpRow.bar:IsShown() and xpRow.frame.height == 17, "AuroUI's flat bar, Blizzard's size")
assert(xpRow.bar.atlas == nil and repRow.bar:IsShown())
assert(point(repRow.frame)[5] == 16, "Blizzard's rows overlap by one")
-- The menus in AuroUI's flat look: Blizzard's frame art and button backgrounds faded, flat surfaces instead.
set("micro.look", "flat")
set("bags.look", "flat")
assert(microContainer.BorderArt.alpha == 0 and microButton.Background.alpha == 0 and engine.Skin:GetRoles(microButton))
assert(bagsBar.BorderArt.alpha == 0 and bagDivider.alpha == 0 and backpack.NormalTexture.alpha == 0)
assert(backpack.icon.mask == nil and backpack.highlightTexture.colorTexture and backpack.SlotHighlightTexture.colorTexture)
backpack:UpdateTextures()
assert(backpack.highlightTexture.colorTexture and backpack.highlightTexture.alpha == 1, "laid again after Blizzard's update")
-- Blizzard's look gives every texture back.
set("micro.look", "blizzard")
set("bags.look", "blizzard")
assert(engine.Layout:ApplyLayout("aurochs"))
assert(microContainer.BorderArt.alpha == 1 and microButton.Background.alpha == 1 and backpack.NormalTexture.alpha == 1)
assert(bagDivider.alpha == 1 and backpack.icon.mask == backpack.SquareMask and backpack.highlightTexture.atlas == "bag-highlight")
assert(backpack.highlightTexture.alpha == 0.4, "Blizzard's look keeps Blizzard's menus")
-- Game icons: every Blizzard texture on the micro button faded but its
-- notification glow, a square icon in AuroUI's flat frame, in an even row of the
-- shared size from the container's left edge; the scale gives way to the size.
microButton.FlashBorder = microButton:CreateTexture()
local nativeWidth, nativeHeight = microButton:GetWidth(), microButton:GetHeight()
set("micro.scale", 0.5)
-- Bar 1's size and spacing by default, so the row matches the action buttons.
set("micro.look", "icons")
assert(bars.db.menuMatch == false and bars:MenuButtonSize() == 28, "own size by default")
set("menuMatch", true)
do
    local _, _, _, bar1Size, bar1Pad = bars:Footprint("1")
    assert(microButton.width == bar1Size and microButton.height == bar1Size, "micro buttons match bar 1")
    local menuSize, menuGap = bars:MenuButtonSize()
    assert(menuSize == bar1Size and menuGap == bar1Pad, "and its spacing")
end
set("menuMatch", false)
for _, name in ipairs({ "LegacyMicroButton", "HousingMicroButton", "ProfessionMicroButton" }) do
    assert(bars.MICRO_ICONS[name], name .. ", on Forever's menu, has a game icon")
end
local microIcon = bars.menus.micro.icons[microButton]
assert(microIcon and microIcon:IsShown() and microButton.Background.alpha == 0 and microButton.FlashBorder.alpha ~= 0)
-- Blizzard's updates show its own icon again: a faded texture set back to full, or
-- a normal texture made after the look was laid. Both stay faded under the game icon.
microButton.Background:SetAlpha(1)
assert(microButton.Background.alpha == 0, "kept faded")
local lateNormal = microButton:CreateTexture()
microButton.GetNormalTexture = function() return lateNormal end
microButton.SetNormalAtlas = microButton.SetNormalAtlas or function() end
bars.MuteMicroAgain(microButton)
assert(lateNormal.alpha == 0 and microIcon.alpha ~= 0 and microButton.FlashBorder.alpha ~= 0, "a new texture faded too")
assert(microButton.width == 28 and microButton.height == 28 and engine.Skin:GetRoles(microButton))
assert(point(microButton)[1] == "BOTTOMLEFT" and point(microButton)[2] == microContainer and point(microButton)[4] == 0)
assert(microContainer.width == 28 and microContainer.height == 28 and microContainer.scale == 1)
assert(near(micro.width, 28 + 4) and near(micro.height, 28 + 4), "the holder follows the row")
-- Flat bag squares: the backpack first, the same size.
set("bags.look", "flat")
assert(backpack.width == 28 and backpack.height == 28 and point(backpack)[2] == bagsBar and point(backpack)[4] == 0)
assert(backpack.NormalTexture.alpha == 0 and bagsBar.width == 28 and bagsBar.scale == 1)
set("menuSize", 32)
assert(microButton.width == 32 and backpack.width == 32 and near(micro.width, 32 + 4))
set("menuSize", 28)
-- Blizzard moving a button lays the row again.
microButton:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 50, 50)
regen()
assert(point(microButton)[2] == microContainer and point(microButton)[4] == 0, "back in the row")
-- In combat the row waits: Blizzard's container refuses resizing then.
microContainer.width = 50
state.combat = true
bars:ArrangeMenu("micro")
assert(microContainer.width == 50, "no resizing in combat")
regen()
assert(microContainer.width == 28, "laid after combat")
-- Blizzard's look: its size, anchors and textures come back.
set("micro.look", "blizzard")
set("bags.look", "blizzard")
set("micro.scale", 1)
assert(not microIcon:IsShown() and microButton.Background.alpha == 1)
assert(microButton:GetWidth() == nativeWidth and microButton:GetHeight() == nativeHeight)
assert(microContainer.width == 300 and microContainer.height == 40 and bagsBar.width == 200)
assert(engine.Layout:ApplyLayout("modern"))assert(engine.Layout:ApplyLayout("aurochs"))
assert(bagsBar.scale == 0.6 and not status:IsShown(), "Aurochs: the saved scale, status bars off again")
set("status.enabled", true)
assert(status:IsShown() and xpRow.bar:IsShown() and status.width == 524)

-- The totem bar (BAR-15): no totem slots, Blizzard keeps it and the editor has no mover.
local totemHolder = env.AuroBarsTotemBar
assert(totemBar:GetParent() == env.UIParent and not totemHolder:IsShown())
assert(not engine.Layout:GetEntry("AuroBars:totem").spec.isActive())
local statusY = at("status").y
-- Totems: in AuroBars' holder on the stack above the pet bar; the status bars move up.
totemBar.numActiveSlots = 4
fire("UPDATE_MULTI_CAST_ACTIONBAR")
regen()
assert(totemBar:GetParent() == totemHolder and totemHolder:IsShown())
assert(engine.Layout:GetEntry("AuroBars:totem").spec.isActive())
assert(at("totem").point == "BOTTOM" and at("totem").y == statusY, "where the status bars were")
assert(at("status").y == statusY + 42 + 6, "the status bars above it")
assert(totemHolder.width == 164)
-- /auro report: the placed totem bar passes; taken back, it warns.
local function selfTest()
    local found = {}
    engine.modules.AuroBars.options.selfTest(function(level, text) found[#found + 1] = level .. " " .. text end)
    return table.concat(found, "\n")
end
assert(not selfTest():find("warn", 1, true), selfTest())
bars.laying = true
totemBar:SetParent(env.UIParent)
bars.laying = false
assert(selfTest():find("warn Totem bar was taken back by Blizzard or another addon.", 1, true))
totemBar:SetParent(totemHolder)
-- Modern: Blizzard's spot beside the screen's middle.
assert(engine.Layout:ApplyLayout("modern"))
assert(at("totem").point == "RIGHT" and at("totem").relPoint == "BOTTOM" and at("totem").x == -28 and at("totem").y == 128)
assert(engine.Layout:ApplyLayout("aurochs"))
-- Off: Blizzard's place; totems gone: the same.
set("totem.enabled", false)
assert(totemBar:GetParent() == env.UIParent and not totemHolder:IsShown())
set("totem.enabled", true)
totemBar.numActiveSlots = 0
fire("UPDATE_MULTI_CAST_ACTIONBAR")
regen()
assert(totemBar:GetParent() == env.UIParent and at("status").y == statusY)

-- Loot rolls (BAR-19): Blizzard's container follows AuroBars' holder, in combat too.
local lootHolder = env.AuroBarsLootRolls
local function blizzardRoll()
    lootRolls:ClearAllPoints()
    lootRolls:SetPoint("BOTTOM", env.UIParent, "BOTTOM", 0, 95)
    lootRolls:Show()
end
local function heldRoll()
    local p = point(lootRolls)
    return lootRolls:GetNumPoints() == 1 and p[1] == "BOTTOM" and p[2] == lootHolder and p[5] == -12
end
assert(engine.Layout:GetEntry("AuroBars:loot").spec.isActive() and lootHolder:IsShown())
state.combat = true
blizzardRoll()
assert(heldRoll(), "a roll that starts in combat goes to AuroBars' spot at once")
state.combat = false
assert(not selfTest():find("Loot rolls", 1, true))
assert(at("loot").point == "BOTTOMRIGHT" and at("loot").y == 360, "a narrow screen: above the unit frames")
-- 1920 wide: between the target frame and the right-edge columns, clear of the menus in the corner.
env.UIParent.width = 1920
bars:Apply()
assert(at("loot").x == -98, "left of both columns")
assert(960 + at("loot").x - 286 > 540, "right of the target frame")
local microTop = at("micro").y + select(2, bars.extras.micro.size())
assert(at("loot").y == microTop + 6, "above the micro menu")
set("micro.enabled", false)
set("bags.enabled", false)
assert(at("loot").y == 12, "level with the bars once the corner is free")
set("bars.5.enabled", false)
assert(at("loot").x == -54, "one column: further right")
set("bars.5.enabled", true)
set("bags.enabled", true)
set("micro.enabled", true)
-- Taken by another addon: the report says so. Off: Blizzard places the next roll.
set("loot.enabled", false)
assert(not lootHolder:IsShown())
blizzardRoll()
assert(point(lootRolls)[2] == env.UIParent and lootRolls:GetNumPoints() == 1)
set("loot.enabled", true)
assert(heldRoll(), "a roll on screen moves as the setting turns on")
bars.db.loot.position = { x = "a" }
assert(#bars:Repair(bars.db) == 1 and at("loot").x == -98 and not bars.db.loot.moved)
lootRolls:Hide()
env.UIParent.width = 1000
bars:Apply()

-- The armor damage figure: above the right-edge columns, wherever Blizzard anchors it.
local armorHolder = env.AuroBarsDurability
local function heldArmor()
    local p = point(armor)
    return armor:GetNumPoints() == 1 and p[1] == "CENTER" and p[2] == armorHolder
end
local function blizzardArmor(y)
    armor:ClearAllPoints()
    armor:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, y)
end
assert(heldArmor() and editModeAnchors == 0, "placed at login, past Edit Mode's bookkeeping")
state.combat = true
blizzardArmor(-300)
assert(heldArmor() and editModeAnchors == 1, "Blizzard's own pass in combat comes back at once")
state.combat = false
-- After a loading screen Blizzard anchors through the Base methods.
armor:ClearAllPointsBase()
armor:SetPointBase("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, -300)
assert(heldArmor() and editModeAnchors == 1, "the Base path is watched too")
assert(not selfTest():find("armor damage", 1, true))
local screenWidth, screenHeight = env.UIParent.width, env.UIParent.height
env.UIParent.width, env.UIParent.height = 1920, 1080
bars:Apply()
local _, columnHeight = bars:Footprint("4")
assert(at("durability").point == "BOTTOMRIGHT" and at("durability").x == -4)
assert(near(at("durability").y, at("4").y + columnHeight + 6), "on top of the columns")
assert(at("durability").y + 75 <= 1080 - 240, "below the minimap")
-- The menus gone from the corner: the columns level with the main bars, the figure with them.
set("micro.enabled", false)
set("bags.enabled", false)
assert(at("4").y == 12 and at("1").y == 12 and near(at("durability").y, 12 + columnHeight + 6))
set("bags.enabled", true)
set("micro.enabled", true)
-- Blizzard's layouts: on top of Blizzard's columns.
assert(engine.Layout:ApplyLayout("modern"))
local _, modernHeight = bars:Footprint("4")
assert(near(at("durability").y, 540 - 77 + modernHeight / 2 + 6))
assert(engine.Layout:ApplyLayout("aurochs"))
-- No room under the minimap, or no columns: beside, above the first loot roll.
env.UIParent.height = 700
bars:Apply()
assert(at("durability").x == -92 and at("durability").y == at("loot").y + 76 + 6)
env.UIParent.height = 1080
set("bars.4.enabled", false)
set("bars.5.enabled", false)
assert(at("durability").x == -4 and at("durability").y == at("loot").y + 82)
set("bars.4.enabled", true)
set("bars.5.enabled", true)
-- Off: back at Blizzard's latest anchor, and Blizzard's passes stand.
set("durability.enabled", false)
assert(not armorHolder:IsShown() and point(armor)[2] == env.UIParent and point(armor)[5] == -300)
blizzardArmor(-310)
assert(point(armor)[5] == -310)
set("durability.enabled", true)
assert(heldArmor())
-- The vehicle seats: beside the columns above the loot roll, and above the figure when that is there too.
local seatsHolder = env.AuroBarsVehicleSeats
seats:ClearAllPoints()
seats:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, -300)
assert(seats:GetNumPoints() == 1 and point(seats)[2] == seatsHolder, "Blizzard's own pass comes back at once")
assert(at("seats").point == "BOTTOMRIGHT" and at("seats").x == -92 and at("seats").y == at("loot").y + 400,
    "above four loot rolls")
env.UIParent.height = 700
bars:Apply()
assert(at("seats").x == -92 and at("seats").y >= at("durability").y + 75 + 6 and at("seats").y + 128 <= 700 - 240,
    "above the armor figure, below the minimap")
seats:SetScale(1.5)
env.UIParent.height = 760
bars:Apply()
assert(at("seats").y + 192 <= 760 - 240, "still below it at Edit Mode's larger size")
seats:SetScale(1)
bars:Apply()
env.UIParent.height = 1080
set("seats.enabled", false)
assert(not seatsHolder:IsShown() and point(seats)[2] == env.UIParent and point(seats)[5] == -300)
set("seats.enabled", true)
assert(point(seats)[2] == seatsHolder)
env.UIParent.width, env.UIParent.height = screenWidth, screenHeight
bars:Apply()

-- Fading: bar 2 on mouseover, to 20 %.
local function tick(seconds)
    for _ = 1, math.floor(seconds / 0.05 + 0.5) do
        for _, frame in ipairs(created) do
            if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, 0.05) end
        end
    end
end
local bar2 = header("2")
set("bars.2.fade", "mouseover")
set("bars.2.fadeAlpha", 20)
tick(0.4)
assert(bar2.alpha == 1, "waits for the delay")
tick(1)
assert(near(bar2.alpha, 0.2) and not bars:IsFadeRunning(), "faded, and the driver sleeps")
-- Hovering a button brings the bar back; leaving fades it again.
bar2.mouseOver = true
env.MultiBarBottomLeftButton3.scripts.OnEnter(env.MultiBarBottomLeftButton3)
tick(0.3)
assert(bar2.alpha == 1 and bars:IsFadeRunning(), "the driver polls while hovered")
bar2.mouseOver = false
env.MultiBarBottomLeftButton3.scripts.OnLeave(env.MultiBarBottomLeftButton3)
tick(1.5)
assert(near(bar2.alpha, 0.2) and not bars:IsFadeRunning())
-- Something on the cursor shows it at once.
state.cursor = "spell"
fire("CURSOR_CHANGED")
tick(0.05)
assert(bar2.alpha == 1)
state.cursor = nil
fire("CURSOR_CHANGED")
tick(1.5)
-- In combat or on mouseover; with a target.
set("bars.2.fade", "combat")
tick(1.5)
assert(near(bar2.alpha, 0.2))
state.combat = true
fire("PLAYER_REGEN_DISABLED")
tick(0.05)
assert(bar2.alpha == 1, "combat shows it at once")
regen()
tick(1.5)
set("bars.2.fade", "target")
state.target = true
fire("PLAYER_TARGET_CHANGED")
tick(0.05)
assert(bar2.alpha == 1)
state.target = false
fire("PLAYER_TARGET_CHANGED")
tick(1.5)
assert(near(bar2.alpha, 0.2))
-- A custom condition.
set("bars.2.fade", "custom")
set("bars.2.fadeCondition", "[mod:shift]show;fade")
state.condition = "show"
fire("MODIFIER_STATE_CHANGED")
tick(0.05)
assert(bar2.alpha == 1)
state.condition = "fade"
fire("MODIFIER_STATE_CHANGED")
tick(1.5)
assert(near(bar2.alpha, 0.2))
-- The layout editor shows faded bars fully.
assert(engine.Layout:SetUnlocked(true))
tick(0.05)
assert(bar2.alpha == 1)
assert(engine.Layout:SetUnlocked(false))
-- Back to always shown: full opacity, nothing left running.
set("bars.2.fade", "never")
assert(bar2.alpha == 1 and bars:FadeState("2") == nil)
-- A bar's own opacity (BAR-16): kept while shown, multiplied by fading, cleared at 100 %.
set("bars.2.alpha", 60)
assert(near(bar2.alpha, 0.6), "the bar's own opacity")
set("bars.2.fade", "mouseover")
set("bars.2.fadeAlpha", 50)
tick(1.5)
assert(near(bar2.alpha, 0.3), "fading works on top of it")
set("bars.2.fade", "never")
assert(near(bar2.alpha, 0.6))
set("bars.2.alpha", 100)
assert(bar2.alpha == 1)
-- Aurochs' default: the micro menu and bag bar fade to nothing until the pointer is over them,
-- as in Classic and Modern. Clicks still reach them; the bag bar shows on its own.
assert(bars.db.micro.fade == "mouseover" and bars.db.bags.fade == "mouseover", "faded by default")
assert(bars.defaultSettings.micro.fadeAlpha == 0 and bars.defaultSettings.bags.fadeAlpha == 0)
tick(1.5)
assert(near(micro.alpha, 0) and near(bagHolder.alpha, 0), "hidden until the pointer is over them")
do -- Blizzard's layouts show them, as Blizzard's own; the setting stays for Aurochs.
    local isBlizzard = engine.Layout.IsBlizzard
    engine.Layout.IsBlizzard = function() return true end
    bars:ApplyFade()
    assert(micro.alpha == 1 and bagHolder.alpha == 1 and bars.db.micro.fade == "mouseover", "shown in Classic and Modern")
    engine.Layout.IsBlizzard = isBlizzard
    bars:ApplyFade()
    tick(1.5)
    assert(near(micro.alpha, 0) and near(bagHolder.alpha, 0), "faded again in Aurochs")
    -- Aurochs with the Info Panel hosting them: both step aside.
    assert(engine.Layout:Publish("AuroPanel", "panelMenus", true))
    bars:Apply()
    assert(bars:MenusViaPanel() and not bars:IsShownBar("micro") and not bars:IsShownBar("bags"), "in the panel")
    -- Blizzard's stay in the hidden holders; nothing else reparents them.
    assert(microContainer:GetParent() == micro and micro.hidden and bagsBar:GetParent() == bagHolder
        and bagHolder.hidden, "Blizzard's kept out of sight by Action Bars")
    assert(engine.Layout:Publish("AuroPanel", "panelMenus", nil))
    bars:Apply()
    assert(bars:IsShownBar("micro") and bars:IsShownBar("bags"), "back when the panel lets go")
    tick(1.5)
end
-- The bag bar's buttons report the pointer (the fade hooks them when it is laid).
bagsBar.GetChildren = function() return backpack end
bars:ApplyFade()
bagHolder.mouseOver = true
backpack.scripts.OnEnter(backpack)
tick(0.3)
assert(bagHolder.alpha == 1 and near(micro.alpha, 0), "the bag bar shows alone")
bagHolder.mouseOver = false
tick(1.5)
assert(near(bagHolder.alpha, 0), "and fades again")
set("bags.fade", "never")
assert(bagHolder.alpha == 1 and near(micro.alpha, 0), "the micro menu stays faded when only the bags are set back")
-- The status bars and the micro menu fade too.
set("status.fade", "mouseover")
set("micro.fade", "mouseover")
tick(1.5)
assert(near(status.alpha, 0) and near(micro.alpha, 0))
micro.mouseOver = true
microButton.scripts.OnEnter(microButton)
tick(0.3)
assert(micro.alpha == 1)
micro.mouseOver = false
set("status.fade", "never")
set("micro.fade", "never")
assert(status.alpha == 1 and micro.alpha == 1)

-- Free bag slots: Blizzard's option.
local freeSlots
for _, setting in ipairs(engine.modules.AuroBars.options.settings) do
    if setting.label == "Free bag slots on the backpack" then freeSlots = setting end
end
assert(freeSlots.get() == false)
freeSlots.set(true)
assert(state.freeSlots == "1" and freeSlots.get() == true)

-- Quick Keybind: Blizzard's mode, from /auro bars bind; not in combat.
state.combat = true
env.SlashCmdList.AUROENGINE("bars bind")
assert(not env.QuickKeybindFrame:IsShown() and state.output[#state.output]:find("after combat"))
regen()
-- The command shows the page; only the secure button opens the mode.
env.SlashCmdList.AUROENGINE("bars bind")
assert(not env.QuickKeybindFrame:IsShown() and state.output[#state.output]:find("click Keybinds"))
local keybinds = engine.modules.AuroBars.options.controls[1].opens()
assert(keybinds == env.AuroBarsKeybind and keybinds.template == "SecureHandlerClickTemplate")
assert(keybinds:GetFrameRef("keybind") == env.QuickKeybindFrame)
assert(keybinds:GetAttribute("_onclick"):find('GetFrameRef("keybind"):Show', 1, true))

-- /auro report: the self-test finds bars that lost Blizzard's buttons.
local function selfTest()
    local results = {}
    for _, module in ipairs(engine:GetModules()) do
        if module.name == "AuroBars" then
            module.options.selfTest(function(level, message) results[#results + 1] = level .. " " .. message end)
        end
    end
    return table.concat(results, "\n")
end
assert(not selfTest():find("fail") and not selfTest():find("warn") and selfTest():find("^pass %d+ bar"))
one:SetParent(env.UIParent)
assert(selfTest():find("warn Bar 1: 1 of 12 buttons were taken back", 1, true), selfTest())
one:SetParent(bar1)
-- A character with no forms: the hidden stance bar is not a failure.
state.forms = 0
assert(not selfTest():find("fail"), selfTest())
state.forms = 3
-- A character with no forms: the hidden stance bar is not a failure.
state.forms = 0
assert(not selfTest():find("fail"), selfTest())
state.forms = 3

-- Edit Mode: Blizzard's bars come back so it can move them, then AuroBars takes them again.
engine.EditMode:Set(true)
assert(selfTest():find("^warn Blizzard's bars are shown"))
assert(one:GetParent() == env.MainActionBarButtonContainer1 and not engine.Cleaner:IsHidden("MainActionBar"))
assert(near(one.scale, 1) and point(one)[2] == env.MainActionBarButtonContainer1)
engine.EditMode:Set(false)
assert(one:GetParent() == bar1 and engine.Cleaner:IsHidden("MainActionBar"))

-- Off: Blizzard's bars back, live -------------------------------------------------------------------

state.combat = true
assert(engine:SetModuleEnabled("AuroBars", false))
assert(one:GetParent() == bar1, "waits for combat to end")
regen()
assert(one:GetParent() == env.MainActionBarButtonContainer1 and one.scale == 1 and main.shownUpdates == nil)
assert(point(one)[1] == "CENTER" and env.MainActionBarButtonContainer1.mouse == true)
assert(env.MultiBarBottomLeftButton1:GetParent() == env.MultiBarBottomLeftButtonContainer1 and leave:GetParent() == main)
assert(not engine.Cleaner:IsHidden("MainActionBar") and engine.Layout:GetBottomStack() == nil)
assert(bar1.hidden and one.HotKey.text == "CTRL-Seite Auf")
-- Blizzard's look back, live.
assert(not bars:IsSkinned(one) and not bars:IsSkinned(extraButton) and one.NormalTexture.alpha == 1)
assert(icon.mask == one.IconMask and point(icon)[1] == "CENTER" and one.highlightTexture.atlas ~= nil)
assert(hotkey.fontObject == "NumberFontNormalSmallGray" and hotkey.font == nil and one.alpha == 1)
assert(one.Name.alpha == 1 and extraButton.style.alpha == 1)
-- The menus and status bars too.
assert(microContainer:GetParent() == env.UIParent and bagsBar:GetParent() == env.UIParent)
assert(not env.AuroBarsStatus:IsShown() and not engine.Cleaner:IsHidden("StatusTrackingBarManager"))
assert(engine:SetModuleEnabled("AuroBars", true))
assert(one:GetParent() == bar1)

-- Repair -------------------------------------------------------------------------------------------

local saved = bars.db
saved.buttonSize, saved.bars["1"].rows, saved.bars["2"].show, saved.bars["4"].position = 500, 0, "maybe", { x = "a" }
saved.bars.pet = nil
saved.skin, saved.rangeTint, saved.desaturate, saved.bars["1"].emptyAlpha = "shiny", 3, "yes", -5
local fixed = bars:Repair(saved)
assert(saved.buttonSize == 40 and saved.bars["1"].rows == 1 and saved.bars["2"].show == "always")
assert(saved.bars["4"].position.point == "RIGHT" and saved.bars["4"].position.y == 22 and saved.bars.pet.size == 30)
assert(saved.skin == "flat" and saved.rangeTint == "icon" and saved.desaturate == true and saved.bars["1"].emptyAlpha == 35)
assert(#fixed == 9)
saved.status.height, saved.micro.scale, saved.bars["2"].fade, saved.status.text, saved.fadeIn = 100, 9, "sometimes", 1, -1
saved.bags = nil
fixed = bars:Repair(saved)
assert(saved.status.height == 10 and saved.micro.scale == 1 and saved.bars["2"].fade == "never")
assert(saved.status.text == "hover" and saved.fadeIn == 0.2 and saved.bags.enabled == true and #fixed == 6)
-- A profile from when the bars could run along AuroPanel: the old choice is dropped, the rest kept.
saved.statusOwned, saved.status.enabled, saved.status.placement = true, false, "panel"
assert(#bars:Repair(saved) == 0 and saved.status.placement == nil and saved.statusOwned == nil)
assert(saved.status.enabled == false, "a choice made stays")
-- A profile from before the micro menu and bag bar used their own size: Match bar 1's buttons off. Once only.
saved.menuOwned, saved.menuMatch = nil, true
bars:Repair(saved)
assert(saved.menuMatch == false and saved.menuOwned, "the upgrade to its own size")
saved.menuMatch = true
bars:Repair(saved)
assert(saved.menuMatch == true, "a choice made since the upgrade stays")

assert(#state.errors == 0, tostring(state.errors[1]))
print("AuroBars: Blizzard's buttons on AuroBars' bars, pages and the page snippet, the grid, the Aurochs layout and "
    .. "stacking, moved bars, the bottom stack, visibility, stance forms, Blizzard's bars parked, re-anchoring, "
    .. "Edit Mode, combat deferral, first-run toggles, short hotkeys, press and hold casting, live restore and "
    .. "repair, and the buttons: flat skin, Blizzard's and Masque, equipped border, range tint, desaturation, "
    .. "empty buttons and the cursor, hotkeys, the range dot, macro names, text sizes, cooldown numbers and "
    .. "extra buttons; progress readers, status bars, the micro menu, bag bar and totem bar, fading, free bag slots and "
    .. "Quick Keybind passed")

-- M5a: AuroFrames' solo frames on the engine unit frame builder: formats and
-- the custom text, colors, names, status, restricted values, frame types
-- through the Cleaner, vehicle, tooltips, the fader, anchored positions that
-- follow the action stack, settings, combat deferral, reload, profiles,
-- migration from the preview and repair of damaged settings.
-- Usage: lua dev/tests/frames.lua [both]   (both: AuroBars loads too)
local client = dofile("dev/tests/support/client.lua")
local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
env.print = function() end
local secret = setmetatable({}, { __tostring = function() return "secret" end })
local state = { combat = false, errors = {}, now = 100, casts = {}, names = { target = "First" },
    health = { default = 40 }, maxHealth = 100, exists = {}, markers = {} }
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return state.now end
env.C_Timer = { After = function() end }

env.UIParent = client.widget("Frame", "UIParent")
env.UIParent.width, env.UIParent.height = 1000, 600
local created = client.install(env)
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.LibStub = function(name, silent)
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function(value) return value == secret end } }
end

-- Widget extras this suite reads.
client.methods.SetAlpha = function(self, value) self.alpha = value end
client.methods.SetFormattedText = function(self, format, ...)
    if self.failFormat then error("restricted text") end
    self.format, self.arguments = format, { ... }
    for i = 1, select("#", ...) do
        if select(i, ...) == secret then self.text = "secret:" .. format; return end
    end
    self.text = string.format(format, ...)
end
-- Status bars take restricted values as they are, as the client's do.
local setValue = client.methods.SetValue
client.methods.SetValue = function(self, value)
    if value == secret then self.value = value; return end
    return setValue(self, value)
end
client.methods.SetSpriteSheetCell = function(self, index) self.marker = index end
client.methods.SetWordWrap = function() end

-- Units.
local function healthOf(unit)
    if state.failHealth then error("restricted health") end
    local value = state.health[unit] or state.health.default
    return value
end
env.UnitExists = function(unit) return state.exists[unit] ~= false end
env.UnitHealth = healthOf
env.UnitHealthMax = function() return state.maxHealth end
env.UnitHealthMissing = function(unit)
    local value = healthOf(unit)
    if value == secret then return secret end
    return state.maxHealth - value
end
env.UnitPower, env.UnitPowerMax = function() return 20 end, function() return 50 end
env.UnitPowerType = function() return 0, state.powerType or "MANA" end
env.UnitName = function(unit) return state.names[unit] or unit end
env.GetUnitName = function(unit) return state.names[unit] or unit end
env.UnitIsUnit = function(a, b) return a == b end
env.UnitIsPlayer = function(unit) return unit == "player" or unit == "vehicle" end
env.UnitClass = function() return "Mage", state.class or "MAGE" end
env.UnitIsTapDenied = function() return state.denied or false end
env.UnitReaction = function() return state.reaction or 2 end
env.UnitIsConnected = function() return not state.offline end
env.UnitIsGhost = function() return state.ghost or false end
env.UnitIsFeignDeath = function() return state.feign or false end
env.UnitIsDeadOrGhost = function() return state.dead or false end
env.UnitIsAFK = function() return state.afk or false end
env.UnitIsDND = function() return false end
env.GetRaidTargetIndex = function(unit) return state.markers[unit] end
env.RAID_CLASS_COLORS = { MAGE = { r = 0.1, g = 0.2, b = 0.9 } }
env.FACTION_BAR_COLORS = { [2] = { r = 0.9, g = 0.1, b = 0.2 } }
env.PowerBarColor = { MANA = { r = 0, g = 0, b = 1 }, RAGE = { r = 0.8, g = 0.2, b = 0.1 } }
env.UnitCastingInfo = function(unit)
    local cast = state.casts[unit]
    if cast then return cast.name, cast.name, 1, cast.start, cast.finish, nil, nil, false end
end
env.UnitChannelInfo = function() end
env.IsShiftKeyDown = function() return state.shift or false end
-- Client color curves evaluate at the unit's health fraction.
env.CreateColor = function(r, g, b, a) return { r, g, b, a } end
env.C_CurveUtil = { CreateColorCurve = function()
    local curve = { points = {} }
    function curve:AddPoint(at, color) self.points[#self.points + 1] = { at, color } end
    return curve
end }
env.UnitHealthPercent = function(unit, _, curve)
    local fraction = state.curveFraction or 0.25
    local color = curve.points[1][2]
    for _, point in ipairs(curve.points) do
        if fraction >= point[1] then color = point[2] end
    end
    return { GetRGB = function() return color[1], color[2], color[3] end,
        GetRGBA = function() return color[1], color[2], color[3], color[4] end }
end
-- Unit watching shows a frame whose unit exists; the attribute driver is recorded.
env.RegisterUnitWatch = function(frame)
    frame.watched = true
    if env.UnitExists(frame.unit) then frame:Show() end
end
env.UnregisterUnitWatch = function(frame) frame.watched = false end
env.RegisterAttributeDriver = function(frame, attribute, condition) frame.driver = { attribute, condition } end
env.UnregisterAttributeDriver = function(frame) frame.driver = nil end
env.GameTooltip = client.widget("GameTooltip", "GameTooltip")
function env.GameTooltip:SetOwner(owner) self.owner = owner end
function env.GameTooltip:GetOwner() return self.owner end
function env.GameTooltip:SetUnit(unit) self.unit = unit end
function env.GameTooltip:Show() self.shown = true end
function env.GameTooltip:Hide() self.shown = false; self.owner = nil end

-- Blizzard's frames, for the Cleaner.
local blizzard = {}
for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame" }) do
    blizzard[name] = client.widget("Frame", name, env.UIParent)
    env[name] = blizzard[name]
end
env.TargetFrameToT = client.widget("Frame", "TargetFrameToT", env.TargetFrame)
env.FocusFrameToT = client.widget("Frame", "FocusFrameToT", env.FocusFrame)
if arg[1] == "both" then
    env.hooksecurefunc = function(object, method, callback)
        local original = object[method]
        object[method] = function(self, ...) original(self, ...); callback(self, ...) end
    end
    local hotkey = client.widget("FontString")
    hotkey:SetText("SHIFT-1")
    env.ActionButton1 = { HotKey = hotkey }
end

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
-- Loads the engine and AuroFrames (and AuroBars for "both") as a login would.
local function boot(withBars)
    -- A reload gives Blizzard's frames back their own parents.
    for name in pairs(blizzard) do env[name]:SetParent(env.UIParent) end
    env.TargetFrameToT:SetParent(env.TargetFrame)
    env.FocusFrameToT:SetParent(env.FocusFrame)
    local e, f = {}, {}
    for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
        load("AuroEngine/" .. file .. ".lua", "AuroEngine", e)
    end
    for _, file in ipairs({ "Frame", "Cast", "Fader", "Core" }) do
        load("AuroFrames/" .. file .. ".lua", "AuroFrames", f)
    end
    if withBars then
        local bars = {}
        load("AuroBars/Hotkeys.lua", "AuroBars", bars)
        load("AuroBars/Core.lua", "AuroBars", bars)
    end
    e.events.scripts.OnEvent(e.events, "ADDON_LOADED", "AuroEngine")
    e.events.scripts.OnEvent(e.events, "PLAYER_LOGIN")
    return e, f
end
local engine, frames = boot(arg[1] == "both")
local function afterCombat()
    state.combat = false
    engine.events.scripts.OnEvent(engine.events, "PLAYER_REGEN_ENABLED")
end
local function profile() return env.AuroEngineDB.namespaces.AuroFrames.profiles.Default end
local function set(key, value)
    local ok, failure = engine:SetOption("AuroFrames", key, value)
    assert(ok, failure)
end
local UnitFrame = engine.UnitFrame
local hidden = engine.Cleaner.hiddenParent

-- Off by default: nothing is built and Blizzard's frames stay.
assert(engine.modules.AuroFrames.status == "ready" and not env.AuroFramesPlayer)
assert(env.PlayerFrame:GetParent() == env.UIParent)
local controls = engine.modules.AuroFrames.options.controls
assert(controls[1].label() == "Enable" and controls[2].label() == "Move")
env.SlashCmdList.AUROENGINE("")
local options = env.AuroEngineOptions
assert(options.rows[1].label.text == "AuroFrames - ready")
options.rows[1].buttons[1]:Click()
assert(controls[1].label() == "Disable")
if arg[1] == "both" then
    env.SlashCmdList.AUROENGINE("bars enable")
    assert(env.ActionButton1.HotKey:GetText() == "S1")
end

-- Six frames at Blizzard's sizes, secure attributes, unit watching; Blizzard's
-- frames are parked by the Cleaner; the targets of targets are lifted out first.
local player, target, focus = env.AuroFramesPlayer, env.AuroFramesTarget, env.AuroFramesFocus
local pet, tot, focusTarget = env.AuroFramesPet, env.AuroFramesTargetTarget, env.AuroFramesFocusTarget
assert(player and target and focus and pet and tot and focusTarget)
assert(player.template == "SecureUnitButtonTemplate" and player.watched and not player.hidden)
assert(player.attributes.unit == "player" and player.attributes["*type1"] == "target"
    and player.attributes["*type2"] == "togglemenu")
assert(player.width == 187 and player.height == 60 and target.width == 189 and target.height == 58)
assert(focus.width == 141 and focus.height == 44 and pet.width == 115 and tot.height == 37)
for name in pairs(blizzard) do assert(env[name]:GetParent() == hidden, name .. " parked") end
assert(env.TargetFrameToT:GetParent() == hidden and env.FocusFrameToT:GetParent() == hidden)

-- Positions keep their screen edge and sit on the action stack (160 when no
-- bar module reports one): player and target 12 above it, either side.
local function point(frame) return frame.points[1] end
assert(point(player)[1] == "BOTTOMRIGHT" and point(player)[2] == env.UIParent and point(player)[3] == "BOTTOM")
assert(point(player)[4] == -250 and point(player)[5] == 172)
assert(point(target)[1] == "BOTTOMLEFT" and point(target)[4] == 250 and point(target)[5] == 172)
assert(point(pet)[1] == "TOPRIGHT" and point(pet)[5] == 160 and point(focusTarget)[4] == 403)
engine.Layout:SetBottomStack("Test", 200)
assert(point(player)[5] == 212 and point(target)[5] == 212, "frames follow the stack")
engine.Layout:SetBottomStack("Test", nil)
assert(point(player)[5] == 172)

-- Text: Blizzard's font with its soft shadow, no outline (the user's M5 choice).
assert(player.nameText.font[1] == env.STANDARD_TEXT_FONT and player.nameText.font[2] == 11
    and player.nameText.font[3] == "")
assert(player.nameText.shadowOffset[1] == 1 and pet.nameText.font[2] == 10)
assert(engine.Appearance:Set(nil, "outline", "thick"))
assert(player.nameText.font[3] == "", "the fixed style ignores the Appearance outline")
assert(engine.Appearance:Set(nil, "outline", "auto"))

-- Health text formats. Missing is the default; full health shows nothing.
assert(player.health.value == 40 and player.health.maximum == 100)
assert(player.valueText.text == "-60" and player.nameText.text == "player")
assert(player.power.value == 20 and player.power.maximum == 50)
local function format(name, unit)
    set("units." .. (unit or "player") .. ".healthFormat", name)
    return (unit and frames.created[unit] or player).valueText.text
end
assert(format("current") == "40" and format("maximum") == "100" and format("currentMax") == "40 / 100")
assert(format("percent") == "40%" and format("currentPercent") == "40 / 40%")
state.maxHealth, state.health.default = 250000, 123456
player.scripts.OnEvent(player, "UNIT_HEALTH", "player")
assert(player.valueText.text == "123.5k / 49%")
set("units.player.numberStyle", "full")
assert(player.valueText.text == "123456 / 49%")
state.maxHealth, state.health.default = 100, 40
set("units.player.numberStyle", "short")
assert(engine:SetOption("AuroFrames", "units.player.healthCustom", "[cur] of [max]") == nil,
    "custom text is disabled until Custom is chosen")
assert(format("custom") == "40 / 100", "the default custom text")
set("units.player.healthCustom", "[cur] of [max] ([perc]%) [missing] [bad] 100%")
assert(player.valueText.text == "40 of 100 (40%) 60 [bad] 100%")
assert(format("none") == "" and player.valueText.hidden)
assert(format("missing") == "-60" and not player.valueText.hidden)
state.health.player = 100
player.scripts.OnEvent(player, "UNIT_HEALTH", "player")
assert(player.valueText.text == "")
state.health.player = nil

-- Restricted health: bars take the value, text gets it as an argument, and
-- the client fades restricted "missing" text at full health.
state.health.target = secret
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.health.value == secret and target.valueText.text == "secret:-%d")
state.curveFraction = 1
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.valueText.textColor[4] == 0, "full restricted health fades")
state.curveFraction = 0.5
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.valueText.textColor[4] == 1)
assert(format("currentMax", "target") == "secret:%d / %d")
assert(format("custom", "target") == "secret:%d / %d")
state.health.target = nil
assert(format("missing", "target") == "-60" and target.valueText.textColor[4] == nil,
    "readable again: the bar text color is back")
target.valueText.failFormat = true
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.valueText.text == "?")
local warnings = engine.Log:Count("warn")
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(engine.Log:Count("warn") == warnings, "one warning until it works again")
target.valueText.failFormat = false
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.valueText.text == "-60")

-- Power text shows on power bars 8 or more high.
set("units.player.powerFormat", "currentMax")
assert(player.powerText.text == "20 / 50" and not player.powerText.hidden)
assert(pet.powerText.hidden, "a 6-high power bar has no text")
set("units.player.powerHeight", 0)
assert(player.power.hidden)
set("units.player.height", 20)
assert(profile().units.player.powerHeight == 0)
set("units.player.powerHeight", 30)
assert(profile().units.player.powerHeight == 12, "the health bar keeps 8")
set("units.player.height", 60)
set("units.player.powerHeight", 10)
set("units.player.powerFormat", "none")

-- Status replaces the value; dead and offline text greys, offline dims.
state.dead = true
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.valueText.text == "Dead" and target.nameText.textColor[1] == 0.6)
state.ghost = true
target.scripts.OnEvent(target, "UNIT_FLAGS", "target")
assert(target.valueText.text == "Ghost")
state.offline = true
target.scripts.OnEvent(target, "UNIT_CONNECTION", "target")
assert(target.valueText.text == "Offline" and target.alpha == 0.5)
state.offline, state.ghost, state.dead, state.afk = nil, nil, nil, true
target.scripts.OnEvent(target, "PLAYER_FLAGS_CHANGED", "target")
assert(target.valueText.text == "AFK" and target.alpha == 1 and target.nameText.textColor[1] == 1)
state.afk = nil
target.scripts.OnEvent(target, "PLAYER_FLAGS_CHANGED", "target")
assert(target.valueText.text == "-60")
target.scripts.OnEvent(target, "UNIT_HEALTH", "player")
assert(target.valueText.text == "-60", "other units' events are ignored")

-- Colors: class, reaction, tapped grey, dark, gradient (readable and by curve).
assert(player.health.barColor[1] == 0.1 and player.health.barColor[3] == 0.9)
assert(target.health.barColor[1] == 0.9 and target.health.barColor[2] == 0.1)
assert(player.power.barColor[3] == 1)
state.denied = true
target.scripts.OnEvent(target, "UNIT_FLAGS", "target")
assert(target.health.barColor[1] == 0.5 and target.health.barColor[2] == 0.5)
state.denied = nil
state.class, state.reaction, state.powerType = secret, secret, secret
player.scripts.OnEvent(player, "UNIT_FACTION", "player")
assert(player.health.barColor[1] == 0.2 and player.health.barColor[2] == 0.55)
state.class, state.reaction, state.powerType = nil, nil, nil
set("units.target.healthColor", "dark")
assert(target.health.barColor[1] == 0.16 and target.health.bg.colorTexture[1] == 0.9 * 0.75)
set("units.target.healthColor", "gradient")
local r, g = UnitFrame:HealthGradient(0.4)
assert(target.health.barColor[1] == r and target.health.barColor[2] == g)
state.health.target, state.curveFraction = secret, 0.5
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
local half = { UnitFrame:HealthGradient(0.5) }
assert(target.health.barColor[1] == half[1] and target.health.barColor[2] == half[2], "the client paints the gradient")
state.health.target = nil
set("units.target.healthColor", "class")
set("units.target.healthBackground", "black")
assert(target.health.bg.colorTexture[1] == 0.06)
set("units.target.healthBackground", "auto")

-- Names: surnames as Blizzard shows them, cut to a length (UTF-8 aware).
state.names.target = "Ünïcode Name"
target.scripts.OnEvent(target, "UNIT_NAME_UPDATE", "target")
assert(target.nameText.text == "Ünïcode Name")
set("units.target.nameLength", 3)
assert(target.nameText.text == "Ünï")
assert(UnitFrame:ShortName(secret, 3) == secret)
set("units.target.nameLength", 0)

-- Raid markers sit outside the frame, away from the screen centre.
assert(target.raidTarget.hidden and target.raidTarget.points[1][1] == "LEFT")
assert(player.raidTarget.points[1][1] == "RIGHT" and player.raidTarget.points[1][3] == "LEFT")
state.markers.target = 8
target.scripts.OnEvent(target, "RAID_TARGET_UPDATE")
assert(not target.raidTarget.hidden and target.raidTarget.marker == 8)
state.markers.target = secret
target.scripts.OnEvent(target, "RAID_TARGET_UPDATE")
assert(not target.raidTarget.hidden and target.raidTarget.marker == secret)
set("showRaidTarget", false)
assert(target.raidTarget.hidden)
set("showRaidTarget", true)
state.markers.target = nil
target.scripts.OnEvent(target, "RAID_TARGET_UPDATE")
assert(target.raidTarget.hidden)

-- Cast bars: above the target and focus; none on the player (M5c).
local cast = target.castBar
assert(cast and focus.castBar and player.castBar == false)
assert(cast.points[1][1] == "BOTTOMLEFT" and cast.points[1][3] == "TOPLEFT")
assert(cast.events.UNIT_SPELLCAST_START == "target")
state.casts.target = { name = "Fireball", start = 99000, finish = 105000 }
cast.scripts.OnEvent(cast, "UNIT_SPELLCAST_START", "target")
assert(not cast.hidden and cast.label.text == "Fireball")
state.casts.target = nil
set("showCastBars", false)
assert(cast.hidden and next(cast.events) == nil)
set("showCastBars", true)

-- A unit that is gone clears its text; tokens without events are polled.
state.exists.target = false
target.scripts.OnEvent(target, "PLAYER_TARGET_CHANGED")
assert(target.nameText.text == "" and target.valueText.text == "")
state.exists.target = nil
state.names.targettarget = "Polled"
assert(tot.events.UNIT_TARGET == "target" and tot.events.PLAYER_TARGET_CHANGED and tot.scripts.OnUpdate)
tot.scripts.OnUpdate(tot, 0.1)
assert(tot.nameText.text ~= "Polled")
tot.scripts.OnUpdate(tot, 0.2)
assert(tot.nameText.text == "Polled" and not target.scripts.OnUpdate)
assert(focusTarget.events.UNIT_TARGET == "focus" and focusTarget.events.PLAYER_FOCUS_CHANGED)
assert(pet.events.UNIT_PET == "player")

-- Vehicles: a secure driver swaps the player frame's unit; events and the
-- cast bar follow it.
assert(player.driver[1] == "unit" and player.driver[2] == "[vehicleui] vehicle; player")
assert(pet.driver[2] == "[vehicleui] player; pet" and not target.driver)
player:SetAttribute("unit", "vehicle")
player.scripts.OnAttributeChanged(player, "unit", "vehicle")
assert(player.unit == "vehicle" and player.events.UNIT_HEALTH == "vehicle" and player.nameText.text == "vehicle")
player:SetAttribute("unit", "player")
player.scripts.OnAttributeChanged(player, "unit", "player")
assert(player.unit == "player" and player.events.UNIT_HEALTH == "player")

-- Tooltips: always, out of combat, with Shift, never; Shift and combat
-- changes refresh the hovered frame's tooltip.
target.scripts.OnEnter(target)
assert(env.GameTooltip.owner == target and env.GameTooltip.unit == "target" and env.GameTooltip.shown)
target.scripts.OnLeave(target)
assert(not env.GameTooltip.shown)
set("units.target.tooltip", "modifier")
target.scripts.OnEnter(target)
assert(not env.GameTooltip.shown)
state.shift = true
local tooltipDriver
for _, frame in ipairs(created) do
    if frame.events.MODIFIER_STATE_CHANGED and frame.scripts.OnEvent and not frame.unit then tooltipDriver = frame end
end
tooltipDriver.scripts.OnEvent(tooltipDriver, "MODIFIER_STATE_CHANGED")
assert(env.GameTooltip.shown and env.GameTooltip.owner == target)
state.shift = false
target.scripts.OnLeave(target)
set("units.target.tooltip", "notCombat")
state.combat = true
target.scripts.OnEnter(target)
assert(not env.GameTooltip.shown)
target.scripts.OnLeave(target)
afterCombat()
set("units.target.tooltip", "never")
target.scripts.OnEnter(target)
assert(not env.GameTooltip.shown)
target.scripts.OnLeave(target)
set("units.target.tooltip", "always")

-- Frame types per frame, through the Cleaner.
assert(engine.ClickFrames:IsRegistered(target) and engine.ClickFrames:Count() == 6)
set("units.target.display", "blizzard")
assert(target.hidden and not target.watched and env.TargetFrame:GetParent() == env.UIParent)
assert(not engine.ClickFrames:IsRegistered(target), "click-casting only binds shown frames")
assert(next(target.events) == nil and next(cast.events) == nil)
assert(env.TargetFrameToT:GetParent() == hidden, "the target of target stays replaced")
set("units.target.display", "both")
assert(not target.hidden and target.watched and env.TargetFrame:GetParent() == env.UIParent)
set("units.target.display", "hidden")
assert(target.hidden and env.TargetFrame:GetParent() == hidden)
set("units.target.display", "ever")
assert(not target.hidden and env.TargetFrame:GetParent() == hidden and cast.events.UNIT_SPELLCAST_START)

-- A frame that cannot draw health gives Blizzard's back until the next change.
state.failHealth = true
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.health.alpha == 0 and env.TargetFrame:GetParent() == env.UIParent)
state.failHealth = false
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.health.alpha == 1)
set("units.target.width", 190)
assert(env.TargetFrame:GetParent() == hidden and target.width == 190)

-- Secure changes wait for combat to end.
state.combat = true
set("units.player.width", 220)
assert(profile().units.player.width == 220 and player.width == 187)
set("units.focus.display", "blizzard")
assert(not focus.hidden and env.FocusFrame:GetParent() == hidden)
afterCombat()
assert(player.width == 220 and focus.hidden and env.FocusFrame:GetParent() == env.UIParent)
set("units.focus.display", "ever")

-- The fader: player and pet fade when nothing needs them.
set("fader.enabled", true)
assert(player.alpha == 1, "a target is selected")
state.exists.target = false
state.health.player = 100
target.scripts.OnEvent(target, "PLAYER_TARGET_CHANGED")
frames:UpdateFader()
assert(player.alpha == 0.3 and pet.alpha == 0.3 and focus.alpha == 1)
set("fader.focus", true)
assert(focus.alpha == 0.3)
player.mouseOver = true
player.scripts.OnEnter(player)
assert(player.alpha == 1 and pet.alpha == 0.3)
player.mouseOver = false
player.scripts.OnLeave(player)
assert(player.alpha == 0.3)
state.casts.player = { name = "Frostbolt", start = 1, finish = 2 }
frames:UpdateFader()
assert(player.alpha == 1, "casting")
state.casts.player = nil
state.combat = true
frames:UpdateFader()
assert(player.alpha == 1, "combat")
afterCombat()
frames:UpdateFader()
assert(player.alpha == 0.3)
state.offline = true
player.scripts.OnEvent(player, "UNIT_CONNECTION", "player")
assert(player.alpha == 0.3, "offline never brightens past the fader")
state.offline = nil
player.scripts.OnEvent(player, "UNIT_CONNECTION", "player")
set("fader.alpha", 50)
assert(player.alpha == 0.5)
set("fader.enabled", false)
assert(player.alpha == 1 and focus.alpha == 1)
set("fader.focus", false)
state.exists.target, state.health.player = nil, nil

-- Movers: anchored positions are saved from their own anchor.
assert(engine.Layout:SetOption("align", false))
env.SlashCmdList.AUROENGINE("frames unlock")
local movers = {}
for _, frame in ipairs(created) do
    if frame.entry and frame.entry.owner == "AuroFrames" then movers[frame.key] = frame end
end
local mover = movers.player
assert(mover and not mover.hidden and mover.width == 220 and mover.height == 60)
assert(point(mover)[1] == "BOTTOMRIGHT" and point(mover)[5] == 172)
mover.scripts.OnDragStart(mover)
mover.centerX, mover.centerY = 300, 250
mover.scripts.OnDragStop(mover)
local positions = profile().positions
assert(positions.player.point == "BOTTOMRIGHT" and positions.player.stack)
assert(positions.player.x == -90 and positions.player.y == 60, positions.player.x .. " " .. positions.player.y)
assert(point(player)[4] == -90 and point(player)[5] == 220)
engine.Layout:SetBottomStack("Test", 100)
assert(point(player)[5] == 160 and point(mover)[5] == 160, "a moved frame still follows the stack")
engine.Layout:SetBottomStack("Test", nil)
assert(engine.Layout:SetOffset(engine.Layout:GetEntry("AuroFrames:player"), "y", 30))
assert(positions.player.y == 30 and point(player)[5] == 190)
local ok, failure = engine.Layout:SetOffset(engine.Layout:GetEntry("AuroFrames:player"), "y", 500)
assert(not ok and failure:find("Enter a number from %-190 to 410"), failure)
env.SlashCmdList.AUROENGINE("frames reset")
assert(positions.player.x == -250 and positions.player.y == 12 and point(player)[5] == 172)
set("units.focus.display", "blizzard")
assert(movers.focus.hidden, "no mover for a Blizzard frame")
set("units.focus.display", "ever")
env.SlashCmdList.AUROENGINE("frames lock")
assert(mover.hidden)
assert(engine.Layout:SetOption("align", true))

-- The page shows one frame at a time; a search shows every frame.
engine:SelectOptionsPage("AuroFrames")
local function rows()
    local list = {}
    for _, row in ipairs(options.page.rows) do list[#list + 1] = row.setting end
    return list
end
local function find(label, key)
    for _, setting in ipairs(rows()) do
        if setting.label == label and (not key or setting.key == key) then return setting end
    end
end
assert(find("Frame type", "units.player.display") and not find("Frame type", "units.target.display"))
assert(not find("Power bar height"), "advanced settings stay hidden")
find("Edit frame").set("target")
assert(find("Frame type", "units.target.display") and not find("Frame type", "units.player.display"))
assert(find("Target frame"))
engine:SelectOptionsPage(nil)

-- The values command hides every number; status still shows.
env.SlashCmdList.AUROENGINE("frames values")
assert(player.valueText.text == "" and player.valueText.hidden)
state.dead = true
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.valueText.text == "Dead" and not target.valueText.hidden)
state.dead = nil
env.SlashCmdList.AUROENGINE("frames values")
assert(player.valueText.text == "-60")

-- Text styles.
set("textStyle", "outline")
assert(player.nameText.font[1]:find("Inter", 1, true) and player.nameText.font[3] == "OUTLINE")
assert(player.nameText.shadowOffset[1] == 0)
set("textStyle", "shadow")
assert(player.nameText.font[3] == "" and player.nameText.shadowOffset[1] == 1)
set("textStyle", "appearance")
assert(engine.Appearance:Set(nil, "outline", "thick"))
assert(player.nameText.font[3] == "THICKOUTLINE")
assert(engine.Appearance:Set(nil, "outline", "auto"))

-- Turning AuroFrames off (deferred in combat) gives every Blizzard frame back.
state.combat = true
options.rows[1].buttons[1]:Click()
assert(player.watched)
afterCombat()
assert(player.hidden and not player.watched and next(player.events) == nil and not player.driver)
for name in pairs(blizzard) do assert(env[name]:GetParent() == env.UIParent, name .. " restored") end
assert(env.TargetFrameToT:GetParent() == env.TargetFrame)
if arg[1] == "both" then assert(env.ActionButton1.HotKey:GetText() == "S1") end
env.SlashCmdList.AUROENGINE("frames enable")
assert(not player.hidden and player.width == 220)

-- Reload: everything comes back from saved settings.
set("units.target.healthFormat", "percent")
positions.player.x = -300
local saved = env.AuroEngineDB
engine, frames = boot()
hidden = engine.Cleaner.hiddenParent
assert(env.AuroEngineDB == saved)
player, target = env.AuroFramesPlayer, env.AuroFramesTarget
assert(player.width == 220 and point(player)[4] == -300 and target.valueText.text == "40%")

-- Profiles switch live; a new profile starts with AuroFrames off.
assert(engine:CreateProfile("Second"))
assert(not engine:IsModuleEnabled("AuroFrames") and env.PlayerFrame:GetParent() == env.UIParent)
env.SlashCmdList.AUROENGINE("frames enable")
assert(player.width == 187 and point(player)[4] == -250 and target.valueText.text == "-60")
assert(engine:SetProfile("Default"))
assert(player.width == 220 and point(player)[4] == -300)
state.combat = true
assert(not engine:SetProfile("Second") and player.width == 220)
state.combat = false

-- Damaged settings return to their defaults instead of stopping the module.
local data = saved.namespaces.AuroFrames.profiles.Default
data.units.player.width, data.units.pet.display, data.positions.focus = 9999, "nonsense", { x = "far" }
data.units.target.powerHeight, data.textStyle = 70, "comic"
local fixed = frames:Repair(data)
assert(#fixed == 5 and data.units.player.width == 187 and data.units.pet.display == "ever")
assert(data.positions.focus.point == "BOTTOMLEFT" and data.units.target.powerHeight == 10 and data.textStyle == "blizzard")

-- Version 2 (the preview) moves to the Ever layout and sizes; a hidden
-- preview frame keeps Blizzard's; health text off stays off.
data._version = 2
data.showHealthText = false
data.units.focus.enabled = false
data.units.player.width, data.units.player.height = 200, 36
data.positions.player = { x = -230, y = -140 }
engine, frames = boot()
hidden = engine.Cleaner.hiddenParent
assert(engine.modules.AuroFrames.status == "ready" and data._version == 3)
assert(data.showHealthText == nil and data.units.player.healthFormat == "none" and data.units.focus.display == "blizzard")
assert(data.units.focus.enabled == nil and data.units.player.width == 187 and data.positions.player.point == "BOTTOMRIGHT")
assert(env.FocusFrame:GetParent() == env.UIParent and env.PlayerFrame:GetParent() == hidden)
print("AuroFrames: solo frames, formats, colors, status, frame types, vehicle, tooltips, fader, anchored "
    .. "positions, settings, combat deferral, reload, profiles, repair and migration passed")

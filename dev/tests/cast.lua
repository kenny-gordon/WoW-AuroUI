-- M5c: the engine cast bar (casts, channels, empowered stages, "Interrupted"
-- and "Failed", restricted values, previews, unit changes), and AuroFrames'
-- frame cast bars, standalone player cast bar and breath and fatigue timers:
-- frame types through the Cleaner, the client fallbacks, vehicles, the layout
-- editor, settings, repair, combat deferral and turning the module off.
-- Usage: lua dev/tests/cast.lua
local client = dofile("dev/tests/support/client.lua")
local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
env.print = function() end
local secret = setmetatable({}, { __tostring = function() return "secret" end })
local state = { combat = false, errors = {}, now = 100, casts = {}, channels = {}, timers = {} }
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return state.now end
env.C_Timer = { After = function() end }
env.INTERRUPTED, env.FAILED = "Interrupted", "Failed"

env.UIParent = client.widget("Frame", "UIParent")
env.UIParent.width, env.UIParent.height = 1000, 600
local created = client.install(env)
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.LibStub = function(name, silent)
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function(value) return value == secret end } }
end

client.methods.SetAlpha = function(self, value) self.alpha = value end
client.methods.SetFormattedText = function(self, format, ...)
    self.format, self.arguments = format, { ... }
    for i = 1, select("#", ...) do
        if select(i, ...) == secret then self.text = "secret:" .. format; return end
    end
    self.text = string.format(format, ...)
end
local setValue = client.methods.SetValue
client.methods.SetValue = function(self, value)
    if value == secret then self.value = value; return end
    return setValue(self, value)
end
client.methods.SetWordWrap = function() end
local setText = client.methods.SetText
client.methods.SetText = function(self, text)
    if self.failText then error("restricted text") end
    return setText(self, text)
end

-- Units: a solo player, a target, and casts read from state.
env.UnitExists = function() return true end
env.UnitHealth, env.UnitHealthMax = function() return 100 end, function() return 100 end
env.UnitHealthMissing = function() return 0 end
env.UnitPower, env.UnitPowerMax = function() return 20 end, function() return 50 end
env.UnitPowerType = function() return 0, "MANA" end
env.UnitName = function(unit) return unit end
env.GetUnitName = function(unit) return unit end
env.UnitIsUnit = function(a, b) return a == b end
env.UnitIsPlayer = function(unit) return unit == "player" end
env.UnitClass = function() return "Mage", "MAGE" end
env.UnitReaction = function() return 2 end
env.UnitIsConnected = function() return true end
for _, query in ipairs({ "UnitIsTapDenied", "UnitIsGhost", "UnitIsFeignDeath", "UnitIsDeadOrGhost", "UnitIsAFK",
    "UnitIsDND" }) do
    env[query] = function() return false end
end
env.RAID_CLASS_COLORS = { MAGE = { r = 0.1, g = 0.2, b = 0.9 } }
env.FACTION_BAR_COLORS = { [2] = { r = 0.9, g = 0.1, b = 0.2 } }
env.PowerBarColor = { MANA = { r = 0, g = 0, b = 1 } }
local function castingInfo(unit)
    if state.failQuery then error("restricted query") end
    local cast = state.casts[unit]
    if cast then
        return cast.name, cast.text or cast.name, 1, cast.start, cast.finish, false, cast.id, cast.blocked or false
    end
end
local function channelInfo(unit)
    local cast = state.channels[unit]
    if cast then
        return cast.name, cast.name, 2, cast.start, cast.finish, false, cast.blocked or false, 7,
            cast.empowered or false, cast.stages or 0
    end
end
env.UnitCastingInfo, env.UnitChannelInfo = castingInfo, channelInfo
env.GetUnitEmpowerStageDuration = function(_, index)
    if state.stageSecret then return secret end
    return 500 + index * 0
end
env.GetUnitEmpowerHoldAtMaxTime = function() return 1000 end
env.UnitHasVehicleUI = function() return state.vehicle or false end
env.CreateColor = function(r, g, b, a) return { r, g, b, a } end
env.RegisterUnitWatch = function(frame) frame.watched = true; frame:Show() end
env.UnregisterUnitWatch = function(frame) frame.watched = false end
env.RegisterAttributeDriver = function(frame, attribute, condition) frame.driver = { attribute, condition } end
env.UnregisterAttributeDriver = function(frame) frame.driver = nil end
function env.GameTooltip:SetOwner(owner) self.owner = owner end
function env.GameTooltip:GetOwner() return self.owner end

-- Mirror timers: index -> { name, value, max, scale, paused, label }.
env.GetMirrorTimerInfo = function(index)
    local timer = state.timers[index]
    if not timer then return "UNKNOWN", 0, 0, 0, 0, "" end
    return timer[1], timer[2], timer[3], timer[4], timer[5], timer[6]
end

-- Blizzard's frames, for the Cleaner.
local blizzard = {}
for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "PlayerCastingBarFrame",
    "MirrorTimerContainer" }) do
    blizzard[name] = client.widget("Frame", name, env.UIParent)
    env[name] = blizzard[name]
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
local e, f = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", e)
end
for _, file in ipairs({ "Frame", "Cast", "PlayerAuras", "ClassResources", "Groups", "Bosses", "FlagCarriers", "RaidTools", "Fader", "Core" }) do load("AuroFrames/" .. file .. ".lua", "AuroFrames", f) end
e.events.scripts.OnEvent(e.events, "ADDON_LOADED", "AuroEngine")
e.events.scripts.OnEvent(e.events, "PLAYER_LOGIN")
local engine, frames = e, f
local CastBar = engine.CastBar
local hidden = engine.Cleaner.hiddenParent
local function afterCombat()
    state.combat = false
    engine.events.scripts.OnEvent(engine.events, "PLAYER_REGEN_ENABLED")
end
local function warnings(key)
    local count = 0
    for _, entry in ipairs(engine.Log.entries) do
        if type(entry) == "table" and entry.event == key then count = count + (entry.count or 1) end
    end
    return count
end
local function fire(bar, event, unit, ...) bar.scripts.OnEvent(bar, event, unit or bar.unit, ...) end
local function advance(bar, seconds)
    state.now = state.now + seconds
    if bar.scripts.OnUpdate then bar.scripts.OnUpdate(bar, seconds) end
end
local function near(a, b) return math.abs(a - b) < 0.001 end

-- The engine bar ------------------------------------------------------------------------

local parent = env.CreateFrame("Frame", nil, env.UIParent)
local bar = CastBar:Create("Test", parent, "target")
assert(bar.hidden and not CastBar:IsEnabled(bar) and next(bar.events) == nil)
CastBar:Configure(bar, { height = 18, textStyle = "blizzard" })
assert(bar.height == 18 and near(bar.icon.width, 18 - 2 * engine.Pixel:Px(1, bar)) and not bar.icon.hidden)
assert(bar.label.font[1] == env.STANDARD_TEXT_FONT and bar.label.font[2] == 12 and bar.label.font[3] == "",
    "Blizzard's font, fitted to the height")
CastBar:SetEnabled(bar, true)
assert(bar.events.UNIT_SPELLCAST_START == "target" and bar.events.UNIT_SPELLCAST_EMPOWER_START == "target")
assert(bar.hidden, "nothing is cast")

-- A cast fills from empty, counts down and hides at the end; "- No Text" is dropped.
state.casts.target = { name = "Opening", text = "Opening - No Text", start = 99000, finish = 102000, id = "c1" }
fire(bar, "UNIT_SPELLCAST_START")
assert(not bar.hidden and bar.label.text == "Opening" and bar.minimum == 0 and bar.maximum == 3)
assert(bar.value == 1 and bar.time.text == "2.0" and bar.scripts.OnUpdate)
local r, g, b = bar:GetStatusBarColor()
assert(near(r, 0.25) and near(b, 0.9) and bar.shield.text == "")
advance(bar, 1)
assert(bar.value == 2 and bar.time.text == "1.0")
advance(bar, 1.5)
assert(bar.hidden and not bar.scripts.OnUpdate, "the cast ended")
state.casts.target = nil

-- Long casts drop the decimal; events for other units are ignored.
state.casts.target = { name = "Fishing", start = state.now * 1000, finish = state.now * 1000 + 21000, id = "c2" }
fire(bar, "UNIT_SPELLCAST_START", "focus")
assert(bar.hidden)
fire(bar, "UNIT_SPELLCAST_START")
assert(bar.time.text == "21" and bar.time.format == "%.0f")
state.casts.target = nil
fire(bar, "UNIT_SPELLCAST_STOP")
assert(bar.hidden)

-- Channels drain.
state.channels.target = { name = "Drain", start = state.now * 1000, finish = state.now * 1000 + 4000 }
fire(bar, "UNIT_SPELLCAST_CHANNEL_START")
assert(not bar.hidden and bar.value == 4)
advance(bar, 1)
assert(bar.value == 3)
state.channels.target = nil
fire(bar, "UNIT_SPELLCAST_CHANNEL_STOP")
assert(bar.hidden)

-- Interrupted: red for a moment, also when the stop arrives first; a late
-- report after that moment shows nothing.
state.casts.target = { name = "Fireball", start = state.now * 1000, finish = state.now * 1000 + 3000, id = "c3" }
fire(bar, "UNIT_SPELLCAST_START")
fire(bar, "UNIT_SPELLCAST_INTERRUPTED", nil, "c3")
r, g, b = bar:GetStatusBarColor()
assert(not bar.hidden and bar.label.text == "Interrupted" and near(r, 0.85) and bar.value == 1)
state.casts.target = nil
fire(bar, "UNIT_SPELLCAST_STOP")
assert(not bar.hidden and bar.label.text == "Interrupted", "the stop keeps the red bar")
advance(bar, 0.5)
assert(not bar.hidden)
advance(bar, 0.3)
assert(bar.hidden and not bar.scripts.OnUpdate, "the red bar goes after its moment")
state.casts.target = { name = "Fireball", start = state.now * 1000, finish = state.now * 1000 + 3000, id = "c4" }
fire(bar, "UNIT_SPELLCAST_START")
state.casts.target = nil
fire(bar, "UNIT_SPELLCAST_STOP")
assert(bar.hidden)
fire(bar, "UNIT_SPELLCAST_INTERRUPTED", nil, "c4")
assert(not bar.hidden and bar.label.text == "Interrupted", "an interrupt just after the stop")
advance(bar, 1)
assert(bar.hidden)
state.now = state.now + 1
fire(bar, "UNIT_SPELLCAST_INTERRUPTED", nil, "c4")
assert(bar.hidden, "a stale interrupt shows nothing")

-- A queued spell that fails leaves the cast alone; the cast itself failing shows Failed.
state.casts.target = { name = "Frostbolt", start = state.now * 1000, finish = state.now * 1000 + 2000, id = "c5" }
fire(bar, "UNIT_SPELLCAST_START")
fire(bar, "UNIT_SPELLCAST_FAILED", nil, "queued")
assert(not bar.hidden and bar.label.text == "Frostbolt")
fire(bar, "UNIT_SPELLCAST_FAILED", nil, secret)
assert(bar.label.text == "Frostbolt", "an unreadable id is not taken as this cast")
fire(bar, "UNIT_SPELLCAST_FAILED", nil, "c5")
assert(bar.label.text == "Failed")
state.casts.target = nil
advance(bar, 1)
assert(bar.hidden)
fire(bar, "UNIT_SPELLCAST_FAILED", nil, "c5")
assert(bar.hidden, "a failure with no cast shows nothing")

-- Casts that cannot be interrupted are grey with a mark; a restricted flag
-- is drawn by the client, or shows grey with ? and is logged once.
state.casts.target = { name = "Shield", start = state.now * 1000, finish = state.now * 1000 + 2000, id = "c6",
    blocked = true }
fire(bar, "UNIT_SPELLCAST_START")
r = bar:GetStatusBarColor()
assert(near(r, 0.55) and bar.shield.text == "X")
state.casts.target.blocked = secret
fire(bar, "UNIT_SPELLCAST_NOT_INTERRUPTIBLE")
assert(bar.shield.text == "?" and warnings("castbar.interruptible") == 1)
fire(bar, "UNIT_SPELLCAST_NOT_INTERRUPTIBLE")
assert(warnings("castbar.interruptible") == 1, "logged once")
local fill = client.widget("Texture")
function fill:SetVertexColorFromBoolean(value, yes, no) self.fromBoolean = { value, yes, no } end
function bar.shield:SetAlphaFromBoolean(value, yes, no) self.alphaFromBoolean = { value, yes, no } end
bar.GetStatusBarTexture = function() return fill end
fire(bar, "UNIT_SPELLCAST_INTERRUPTIBLE")
assert(fill.fromBoolean[1] == secret and near(fill.fromBoolean[2][1], 0.55) and near(fill.fromBoolean[3][1], 0.25))
assert(bar.shield.alphaFromBoolean[1] == secret and bar.shield.text == "X")
bar.GetStatusBarTexture = nil
state.casts.target = nil
fire(bar, "UNIT_SPELLCAST_STOP")

-- Restricted names reach the client as they are; unreadable times show ?.
state.casts.target = { name = secret, text = secret, start = secret, finish = secret, id = secret }
fire(bar, "UNIT_SPELLCAST_START")
assert(not bar.hidden and bar.label.text == secret and bar.time.text == "?" and warnings("castbar.progress") == 1)
state.casts.target = nil
fire(bar, "UNIT_SPELLCAST_STOP")

-- The client's own timer drives the fill when it has one; a restricted
-- duration still fills, without a readable time.
local applied
bar.SetTimerDuration = function(self, duration, _, direction) applied = { duration, direction } end
env.Enum = { StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 } }
local duration = { GetRemainingDuration = function() return 1.5 end }
env.UnitCastingDuration = function() return duration end
env.UnitChannelDuration = function() return secret end
state.casts.target = { name = "Heal", start = secret, finish = secret, id = "c7" }
fire(bar, "UNIT_SPELLCAST_START")
assert(applied[1] == duration and applied[2] == 0 and bar.time.text == "1.5" and bar.scripts.OnUpdate)
state.casts.target = nil
state.channels.target = { name = "Tranquility", start = secret, finish = secret }
fire(bar, "UNIT_SPELLCAST_CHANNEL_START")
assert(applied[1] == secret and applied[2] == 1 and bar.time.text == "?" and not bar.scripts.OnUpdate)
state.channels.target = nil
fire(bar, "UNIT_SPELLCAST_CHANNEL_STOP")
bar.SetTimerDuration, env.Enum, env.UnitCastingDuration, env.UnitChannelDuration = nil, nil, nil, nil

-- Empowered casts fill up, hold at the last stage and mark each stage.
bar.width = 200
state.channels.target = { name = "Fire Breath", start = state.now * 1000,
    finish = state.now * 1000 + 2000, empowered = true, stages = 4 }
fire(bar, "UNIT_SPELLCAST_EMPOWER_START")
assert(not bar.hidden and bar.maximum == 3 and bar.value == 0, "the hold is part of the bar")
local marks = 0
for _, mark in ipairs(bar.marks) do
    if not mark.hidden then marks = marks + 1 end
end
assert(marks == 3 and near(bar.marks[1].points[1][4], 200 / 6) and near(bar.marks[3].points[1][4], 100))
advance(bar, 1)
assert(bar.value == 1, "it fills up")
state.stageSecret = true
fire(bar, "UNIT_SPELLCAST_EMPOWER_UPDATE")
assert(bar.marks[1].hidden and warnings("castbar.stages") == 1, "no marks without readable stages")
state.stageSecret = false
state.channels.target = nil
fire(bar, "UNIT_SPELLCAST_EMPOWER_STOP")
assert(bar.hidden and bar.marks[1].hidden)

-- Options: no icon, no time.
CastBar:Configure(bar, { height = 14, showIcon = false, showTime = false })
assert(bar.icon.hidden and bar.time.hidden and bar.label.points[1][4] == 4 and bar.label.font[2] == 8)
state.casts.target = { name = "Bolt", start = state.now * 1000, finish = state.now * 1000 + 2000, id = "c8" }
fire(bar, "UNIT_SPELLCAST_START")
assert(bar.time.text == "")
state.casts.target = nil
fire(bar, "UNIT_SPELLCAST_STOP")

-- The cast's target under the bar (PLT-06), restricted names included; off by default.
assert(bar.target.hidden and bar.target.text == "")
CastBar:Configure(bar, { height = 14, showTarget = true })
assert(not bar.target.hidden and bar.target.points[1][1] == "TOPRIGHT")
state.casts.target = { name = "Bolt", start = state.now * 1000, finish = state.now * 1000 + 2000, id = "c9" }
fire(bar, "UNIT_SPELLCAST_START")
assert(bar.target.text == "targettarget", "the unit's target")
local unitName = env.UnitName
env.UnitName = function() return secret end
fire(bar, "UNIT_SPELLCAST_DELAYED")
assert(bar.target.text == secret, "a restricted name goes to the client")
env.UnitName = function() return nil end
fire(bar, "UNIT_SPELLCAST_DELAYED")
assert(bar.target.text == "", "no target, no name")
env.UnitName = unitName
state.casts.target = nil
fire(bar, "UNIT_SPELLCAST_STOP")
CastBar:Configure(bar, { height = 14, showIcon = false, showTime = false })
assert(bar.target.hidden)

-- A preview for the layout editor; the bar follows a new unit.
CastBar:SetPreview(bar, true)
assert(not bar.hidden and bar.label.text == "Cast bar" and bar.value == 0.6)
CastBar:SetPreview(bar, false)
assert(bar.hidden)
CastBar:SetUnit(bar, "focus")
assert(bar.events.UNIT_SPELLCAST_START == "focus")

-- Without the cast API, or when it fails, the bar stays hidden and says so once.
state.failQuery = true
state.casts.focus = { name = "Bolt", start = 1, finish = 2 }
fire(bar, "UNIT_SPELLCAST_START")
assert(bar.hidden and warnings("castbar.query") == 1)
state.failQuery, state.casts.focus = false, nil
env.UnitCastingInfo = nil
fire(bar, "UNIT_SPELLCAST_START")
assert(bar.hidden and warnings("castbar.api") == 1 and not CastBar:IsSupported())
env.UnitCastingInfo = castingInfo

-- A client without some events: they are skipped and the rest still register.
local picky = CastBar:Create("Test", parent, "player")
picky.RegisterUnitEvent = function(self, event, unit)
    if event:find("EMPOWER") then error("unknown event") end
    self.events[event] = unit
end
picky.RegisterEvent = function(_, event) error("unknown event " .. event) end
CastBar:SetEnabled(picky, true)
assert(picky.events.UNIT_SPELLCAST_START == "player" and picky.events.UNIT_SPELLCAST_EMPOWER_START == nil)
CastBar:SetEnabled(bar, false)
assert(bar.hidden and next(bar.events) == nil)
assert(#state.errors == 0, tostring(state.errors[1]))

-- AuroFrames ----------------------------------------------------------------------------

local function set(key, value)
    local ok, failure = engine:SetOption("AuroFrames", key, value)
    assert(ok, failure)
end
local function profile() return env.AuroEngineDB.namespaces.AuroFrames.profiles.Default end
assert(not env.AuroFramesCastBar, "nothing is built while AuroFrames is off")
assert(engine:SetModuleEnabled("AuroFrames", true))

-- Frame cast bars above the target and focus, in the frames' text style.
local target = env.AuroFramesTarget
local cast = target.castBar
assert(cast and cast.height == 16 and cast.points[1][1] == "BOTTOMLEFT" and cast.points[1][3] == "TOPLEFT")
assert(cast.events.UNIT_SPELLCAST_INTERRUPTED == "target" and env.AuroFramesPlayer.castBar == false)
set("castHeight", 20)
assert(cast.height == 20 and cast.label.font[2] == 13)
set("textStyle", "outline")
assert(cast.label.font[3] == "OUTLINE")
set("textStyle", "blizzard")
set("showCastBars", false)
assert(next(cast.events) == nil)
assert(engine:SetOption("AuroFrames", "castHeight", 22) == nil, "the height waits for the cast bars")
set("showCastBars", true)

-- The standalone player cast bar replaces Blizzard's, at a fixed height above the bottom edge.
local holder = env.AuroFramesCastBar
local standalone = holder.bar
assert(holder and not holder.hidden and holder.width == 220 and holder.height == 18)
assert(holder.points[1][1] == "BOTTOM" and holder.points[1][3] == "BOTTOM" and holder.points[1][5] == 228)
assert(standalone.allPoints == holder and standalone.events.UNIT_SPELLCAST_START == "player")
assert(env.PlayerCastingBarFrame:GetParent() == hidden)
state.casts.player = { name = "Frostbolt", start = state.now * 1000, finish = state.now * 1000 + 2000, id = "p1" }
fire(standalone, "UNIT_SPELLCAST_START")
assert(not standalone.hidden and standalone.label.text == "Frostbolt")
state.casts.player = nil
fire(standalone, "UNIT_SPELLCAST_STOP")
set("castBar.width", 300)
set("castBar.height", 22)
set("castBar.showIcon", false)
assert(holder.width == 300 and holder.height == 22 and standalone.height == 22 and standalone.icon.hidden)

-- Frame types: Blizzard's, both, none.
set("castBar.display", "blizzard")
assert(holder.hidden and next(standalone.events) == nil and env.PlayerCastingBarFrame:GetParent() == env.UIParent)
assert(engine:SetOption("AuroFrames", "castBar.width", 250) == nil, "size waits for AuroUI's bar")
set("castBar.display", "both")
assert(not holder.hidden and env.PlayerCastingBarFrame:GetParent() == env.UIParent)
set("castBar.display", "hidden")
assert(holder.hidden and env.PlayerCastingBarFrame:GetParent() == hidden)
set("castBar.display", "auro")

-- A client without the cast API keeps Blizzard's bar.
env.UnitCastingInfo = nil
set("castBar.showTime", false)
assert(holder.hidden and env.PlayerCastingBarFrame:GetParent() == env.UIParent)
env.UnitCastingInfo = castingInfo
set("castBar.showTime", true)
assert(not holder.hidden and env.PlayerCastingBarFrame:GetParent() == hidden)

-- In a vehicle the bar shows the vehicle's casts, as the player frame does.
local player = env.AuroFramesPlayer
player:SetAttribute("unit", "vehicle")
player.scripts.OnAttributeChanged(player, "unit", "vehicle")
assert(standalone.unit == "vehicle" and standalone.events.UNIT_SPELLCAST_START == "vehicle")
player:SetAttribute("unit", "player")
player.scripts.OnAttributeChanged(player, "unit", "player")
assert(standalone.unit == "player")
set("units.player.display", "blizzard")
state.vehicle = true
holder.scripts.OnEvent(holder, "UNIT_ENTERED_VEHICLE", "player")
assert(standalone.unit == "vehicle", "without AuroUI's player frame it asks the client")
state.vehicle = false
holder.scripts.OnEvent(holder, "UNIT_EXITED_VEHICLE", "player")
assert(standalone.unit == "player")
set("units.player.display", "auro")

-- Breath and fatigue timers replace Blizzard's at its spot.
local timers = env.AuroFramesMirrorTimers
assert(timers and not timers.hidden and env.MirrorTimerContainer:GetParent() == hidden)
assert(timers.points[1][1] == "TOP" and timers.points[1][5] == -172 and timers.width == 220 and timers.height == 62)
assert(timers.bars[1].hidden and not timers.scripts.OnUpdate, "no timer, no updates")
timers.scripts.OnEvent(timers, "MIRROR_TIMER_START", "BREATH", 60000, 60000, -1, 0, "Breath")
local breath = timers.bars[1]
r, g, b = breath:GetStatusBarColor()
assert(not breath.hidden and breath.label.text == "Breath" and breath.value == 60000 and breath.time.text == "60")
assert(near(r, 0.25) and near(b, 1) and timers.scripts.OnUpdate)
state.now = state.now + 10
timers.scripts.OnUpdate(timers, 0.2)
assert(breath.value == 50000 and breath.time.text == "50")
timers.scripts.OnEvent(timers, "MIRROR_TIMER_START", "EXHAUSTION", 30000, 60000, -1, 0, "Fatigue")
r = timers.bars[2]:GetStatusBarColor()
assert(not timers.bars[2].hidden and timers.bars[2].label.text == "Fatigue" and near(r, 1))
assert(timers.bars[2].points[1][5] == -22, "the second timer stacks under the first")
timers.scripts.OnEvent(timers, "MIRROR_TIMER_PAUSE", "BREATH", 1)
state.now = state.now + 10
timers.scripts.OnUpdate(timers, 0.2)
assert(breath.value == 50000, "paused")
timers.scripts.OnEvent(timers, "MIRROR_TIMER_STOP", "BREATH")
assert(timers.bars[1].label.text == "Fatigue" and timers.bars[2].hidden, "the rest move up")
timers.scripts.OnEvent(timers, "MIRROR_TIMER_STOP", "EXHAUSTION")
assert(timers.bars[1].hidden and not timers.scripts.OnUpdate)
-- After a reload (or any change) the running timers are read back.
state.timers[1] = { "BREATH", 20000, 60000, -1, 0, "Breath" }
set("textStyle", "shadow")
assert(not timers.bars[1].hidden and timers.bars[1].value == 20000)
set("textStyle", "blizzard")
state.timers[1] = nil
timers.scripts.OnEvent(timers, "MIRROR_TIMER_STOP", "BREATH")
set("mirror.display", "blizzard")
assert(timers.hidden and next(timers.events) == nil and env.MirrorTimerContainer:GetParent() == env.UIParent)
set("mirror.display", "auro")
-- A client without mirror timer information keeps Blizzard's.
local info = env.GetMirrorTimerInfo
env.GetMirrorTimerInfo = nil
set("mirror.display", "both")
set("mirror.display", "auro")
assert(timers.hidden and env.MirrorTimerContainer:GetParent() == env.UIParent)
env.GetMirrorTimerInfo = info
set("mirror.display", "both")
set("mirror.display", "auro")
assert(not timers.hidden and env.MirrorTimerContainer:GetParent() == hidden)

-- The layout editor shows samples and movers for both; moving saves the position.
assert(engine.Layout:SetUnlocked(true))
assert(not standalone.hidden and standalone.label.text == "Player cast bar")
assert(not timers.bars[1].hidden and timers.bars[1].label.text == "Breath")
local entry = engine.Layout:GetEntry("AuroFrames:castbar")
assert(entry and engine.Layout:GetEntry("AuroFrames:mirror"))
engine.Layout:Nudge(entry, 0, 10)
assert(profile().positions.castbar.y == 238 and holder.points[1][5] == 238)
assert(engine.Layout:SetUnlocked(false))
assert(standalone.hidden and timers.bars[1].hidden)
assert(engine.Layout:Reset("AuroFrames"))
assert(profile().positions.castbar.y == 228 and holder.points[1][5] == 228)

-- Damaged settings go back to their defaults.
profile().castBar.width, profile().mirror.display, profile().castBar.showIcon = "wide", "huge", 3
profile().castHeight, profile().positions.mirror = 99, { x = "top" }
local fixed = frames:Repair(profile())
table.sort(fixed)
assert(table.concat(fixed, ",") == "castBar.showIcon,castBar.width,castHeight,mirror.display,mirror.position",
    table.concat(fixed, ","))
assert(profile().castBar.width == 220 and profile().mirror.display == "auro" and profile().castHeight == 16)

-- In combat a frame type change waits; Blizzard's bar comes back after it.
state.combat = true
set("castBar.display", "blizzard")
assert(env.PlayerCastingBarFrame:GetParent() == hidden)
afterCombat()
assert(holder.hidden and env.PlayerCastingBarFrame:GetParent() == env.UIParent)
set("castBar.display", "auro")
assert(env.PlayerCastingBarFrame:GetParent() == hidden)

-- Turning AuroFrames off gives every Blizzard bar back and silences AuroUI's.
assert(engine:SetModuleEnabled("AuroFrames", false))
assert(holder.hidden and timers.hidden and next(standalone.events) == nil and next(timers.events) == nil)
assert(next(cast.events) == nil)
assert(env.PlayerCastingBarFrame:GetParent() == env.UIParent and env.MirrorTimerContainer:GetParent() == env.UIParent)
assert(engine:SetModuleEnabled("AuroFrames", true))
assert(not holder.hidden and env.PlayerCastingBarFrame:GetParent() == hidden)
assert(env.MirrorTimerContainer:GetParent() == hidden)
assert(#state.errors == 0, tostring(state.errors[1]))

print("AuroEngine and AuroFrames: cast bars, empowered stages, interrupted and failed casts, restricted values, "
    .. "standalone player cast bar, mirror timers, frame types, vehicles, layout, repair and combat passed")

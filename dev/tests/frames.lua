local client = dofile("dev/tests/support/client.lua")
local env = setmetatable({}, { __index = _G })
env._G = env
env.UIParent, env.UISpecialFrames, env.SlashCmdList = {}, {}, {}
function env.UIParent:GetCenter() return 500, 300 end
function env.UIParent:GetEffectiveScale() return 1 end
function env.UIParent:GetWidth() return 1000 end
function env.UIParent:GetHeight() return 600 end
env.GetUnitName = function() return "Test Character" end
env.IsLoggedIn = function() return false end
local state = { combat = false, errors = {}, failHealth = false, names = { target = "First" } }
state.now, state.casts = 100, {}
local secretHealth = {}
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.LibStub = function(name, silent)
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function(value) return value == secretHealth end } }
end
env.RAID_CLASS_COLORS = { MAGE = { r = 0.1, g = 0.2, b = 0.9 } }
env.FACTION_BAR_COLORS = { [2] = { r = 0.9, g = 0.1, b = 0.2 } }
env.PowerBarColor = { RAGE = { r = 0.8, g = 0.2, b = 0.1 }, [0] = { r = 0, g = 0, b = 1 } }
env.UnitIsPlayer = function(unit) return unit == "player" end
env.UnitClass = function() return "Mage", state.class or "MAGE" end
env.UnitIsTapDenied = function() return state.denied or false end
env.UnitIsConnected = function() if state.disconnected then return false end; return state.connected == nil and true or state.connected end
env.UnitIsGhost = function() return state.ghost end
env.UnitIsFeignDeath = function() return state.feign end
env.UnitIsDeadOrGhost = function() return state.dead end
env.GetRaidTargetIndex = function(unit)
    if state.failMarker then error("marker unavailable") end
    return state.markers and state.markers[unit]
end
env.UnitReaction = function() return state.reaction or 2 end
env.UnitPowerType = function() return 0, state.powerType or "RAGE" end
env.GetTime = function() return state.now end
env.UnitCastingInfo = function(unit)
    local cast = state.casts[unit]
    if cast and cast.kind == "cast" then
        return cast.name, cast.text, cast.texture, cast.start, cast.finish, nil, nil, cast.blocked
    end
end
env.UnitChannelInfo = function(unit)
    local cast = state.casts[unit]
    if cast and cast.kind == "channel" then
        return cast.name, cast.text, cast.texture, cast.start, cast.finish, nil, cast.blocked
    end
end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.print = function() end
env.UnitName = function(unit) return state.names[unit] or unit end
env.UnitHealthMax = function() return 100 end
env.UnitPowerMax = function() return 50 end
env.UnitPower = function() return 20 end
env.UnitHealth = function()
    if state.failHealth then error("restricted health") end
    if state.secretHealth then return secretHealth end
    return 40
end
env.RegisterUnitWatch = function(frame) frame.watched = true end
env.UnregisterUnitWatch = function(frame) frame.watched = false end
env.GameTooltip = {}
function env.GameTooltip:SetOwner(owner, anchor) self.owner, self.anchor = owner, anchor end
function env.GameTooltip:GetOwner() return self.owner end
function env.GameTooltip:SetUnit(unit) self.unit = unit end
function env.GameTooltip:Show() self.visible = true end
function env.GameTooltip:Hide() self.visible = false end

local function widget()
    local object = { scripts = {}, events = {}, attributes = {} }
    function object:SetSize(width, height) self.width, self.height = width, height end
    function object:SetAllPoints() end
    function object:SetFrameLevel(level) self.level = level end
    function object:GetFrameLevel() return self.level or 1 end
    function object:SetHeight() end
    function object:SetWidth() end
    function object:SetScrollChild(child) self.scrollChild = child end
    function object:SetVerticalScroll(value) self.scroll = value end
    function object:SetAutoFocus() end
    function object:SetMaxLetters() end
    function object:ClearFocus() end
    function object:SetPoint(...) self.point = {...} end
    function object:ClearAllPoints() self.point = nil end
    function object:GetCenter() return self.centerX or 500, self.centerY or 300 end
    function object:GetEffectiveScale() return 1 end
    function object:SetClampedToScreen() end
    function object:SetFrameStrata() end
    function object:SetMovable() end
    function object:EnableMouse() end
    function object:RegisterForDrag() end
    function object:StartMoving() self.moving = true end
    function object:StopMovingOrSizing() self.moving = false end
    function object:SetAttribute(key, value) self.attributes[key] = value end
    function object:RegisterForClicks() end
    function object:SetBackdrop() end
    function object:SetBackdropBorderColor() end
    function object:SetStatusBarTexture() end
    function object:SetTexture(texture) self.texture = texture end
    function object:SetTexCoord(...) self.texCoord = {...} end
    function object:SetSpriteSheetCell(index, columns, rows)
        if index == secretHealth and state.failSecretMarker then error("no marker") end
        self.marker, self.columns, self.rows = index, columns, rows
    end
    function object:SetStatusBarColor(...) self.color = { ... } end
    function object:SetMinMaxValues(minimum, maximum) self.minimum, self.maximum = minimum, maximum end
    function object:SetValueStep(value) self.step = value end
    function object:SetObeyStepOnDrag() end
    function object:SetChecked(value) self.checked = value end
    function object:GetChecked() return self.checked end
    function object:SetValue(value)
        self.value = value
        if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
    end
    function object:SetAlpha(value) self.alpha = value end
    function object:SetText(value) self.text = value end
    function object:SetFormattedText(format, ...)
        if self.failFormat then error("restricted text") end
        self.formatArguments = { ... }
        self.text = state.secretHealth and "secret" or string.format(format, ...)
    end
    function object:GetText() return self.text end
    function object:SetJustifyH() end
    function object:SetWordWrap() end
    function object:SetTextColor(...) self.textColor = { ... } end
    function object:SetColorTexture(...) self.colorTexture = { ... } end
    function object:SetBackdropColor(...) self.backdropColor = { ... } end
    function object:SetScript(name, fn) self.scripts[name] = fn end
    function object:RegisterEvent(name) self.events[name] = true end
    function object:RegisterUnitEvent(name, unit)
        if state.failUnitEvent == name then error("unit filtering unavailable") end
        self.events[name] = unit
    end
    function object:UnregisterEvent(name) self.events[name] = nil end
    function object:UnregisterAllEvents() self.events = {} end
    function object:Hide() self.hidden = true end
    function object:Show()
        self.hidden = false
        if self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function object:IsShown() return not self.hidden end
    function object:CreateFontString() return widget() end
    function object:CreateTexture(_, layer)
        local texture = widget()
        texture.layer = layer
        self.textures = self.textures or {}
        self.textures[#self.textures + 1] = texture
        return texture
    end
    return client.extend(object)
end
client.extend(env.GameTooltip)
local allFrames = {}
-- Movers are the frames the layout editor gives an entry.
local function findMovers()
    local found = {}
    for _, frame in ipairs(allFrames) do
        if frame.entry then found[#found + 1] = frame end
    end
    return found
end
local movers = setmetatable({}, {
    __index = function(_, index) return findMovers()[index] end,
    __len = function() return #findMovers() end,
})
env.CreateFrame = function(kind, name, _, template)
    if template and template:find("SecureUnitButtonTemplate", 1, true) then assert(not state.combat) end
    local frame = widget()
    allFrames[#allFrames + 1] = frame
    if name then env[name] = frame end
    return frame
end
env.PlayerFrame, env.TargetFrame = {}, {}
if arg[1] == "both" then
    env.hooksecurefunc = function(object, method, callback)
        local original = object[method]
        object[method] = function(self, ...)
            original(self, ...)
            callback(self, ...)
        end
    end
    local hotkey = widget()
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
local engine, frames = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
load("AuroFrames/Frame.lua", "AuroFrames", frames)
load("AuroFrames/Color.lua", "AuroFrames", frames)
load("AuroFrames/Cast.lua", "AuroFrames", frames)
load("AuroFrames/Core.lua", "AuroFrames", frames)
if arg[1] == "both" then
    local bars = {}
    load("AuroBars/Hotkeys.lua", "AuroBars", bars)
    load("AuroBars/Core.lua", "AuroBars", bars)
end
local events = engine.events
events.scripts.OnEvent(events, "ADDON_LOADED", "AuroEngine")
events.scripts.OnEvent(events, "PLAYER_LOGIN")
assert(engine.modules.AuroFrames.status == "ready" and not env.AuroFramesPlayer)
local controls = engine.modules.AuroFrames.options.controls
assert(controls[1].label() == "Enable" and controls[2].label() == "Move")
env.SlashCmdList.AUROENGINE("")
local options = env.AuroEngineOptions
assert(options and options.rows[1].label.text == "AuroFrames - ready")
options.rows[1].buttons[1]:Click()
assert(options.rows[1].buttons[1]:GetText() == "Disable")
assert(controls[1].label() == "Disable")
if arg[1] == "both" then
    env.SlashCmdList.AUROENGINE("bars enable")
    assert(env.ActionButton1.HotKey:GetText() == "S1")
end
local player, target = env.AuroFramesPlayer, env.AuroFramesTarget
assert(player and target and player.watched and target.watched)
assert(player.attributes.unit == "player" and player.attributes["*type1"] == "target")
assert(player.attributes["*type2"] == "togglemenu" and player.point[2] == env.UIParent)
assert(player.health.value == 40 and player.health.maximum == 100)
assert(player.healthText.text == "40 / 100")
assert(player.power.value == 20 and player.power.maximum == 50)
assert(target.raidTarget.hidden and target.events.RAID_TARGET_UPDATE)
state.markers = {target = 8}
target.scripts.OnEvent(target, "RAID_TARGET_UPDATE")
assert(not target.raidTarget.hidden and target.raidTarget.marker == 8)
state.markers.target = 3
target.scripts.OnEvent(target, "PLAYER_TARGET_CHANGED")
assert(target.raidTarget.marker == 3)
state.markers.target = secretHealth
target.scripts.OnEvent(target, "RAID_TARGET_UPDATE")
assert(not target.raidTarget.hidden and target.raidTarget.marker == secretHealth)
state.failSecretMarker = true
target.scripts.OnEvent(target, "RAID_TARGET_UPDATE")
assert(target.raidTarget.hidden)
state.failSecretMarker = nil
state.markers.target = 2
local markerSetting
for _, setting in ipairs(engine.modules.AuroFrames.options.settings) do
    if setting.label == "Show raid target markers" then markerSetting = setting end
end
assert(markerSetting.label == "Show raid target markers")
markerSetting.set(false)
assert(target.raidTarget.hidden)
state.combat = true
markerSetting.set(true)
assert(target.raidTarget.hidden)
state.combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(not target.raidTarget.hidden and target.raidTarget.marker == 2)
state.markers.target = nil
target.scripts.OnEvent(target, "RAID_TARGET_UPDATE")
assert(target.raidTarget.hidden)
local cast = target.castBar
assert(cast.hidden and cast.events.UNIT_SPELLCAST_START == "target")
state.casts.target = {kind = "cast", name = "Fireball", text = "Fireball", texture = 123,
    start = 99000, finish = 105000}
cast.scripts.OnEvent(cast, "UNIT_SPELLCAST_START", "target")
assert(not cast.hidden and cast.label.text == "Fireball" and cast.icon.texture == 123)
assert(cast.value == 1 and cast.time.text == "5.0" and cast.shield.text == "")
state.now = 102
cast.scripts.OnUpdate(cast, 0.1)
assert(cast.value == 3 and cast.time.text == "3.0")
state.casts.target = {kind = "channel", name = "Channel", text = "Channel", texture = 456,
    start = 101000, finish = 106000, blocked = true}
cast.scripts.OnEvent(cast, "UNIT_SPELLCAST_CHANNEL_START", "target")
assert(cast.channel and cast.value == 4 and cast.time.text == "4.0" and cast.shield.text == "X")
state.now = 106
cast.scripts.OnUpdate(cast, 0.1)
assert(cast.hidden and not cast.scripts.OnUpdate)
state.now = 102
state.casts.target = nil
cast.scripts.OnEvent(cast, "UNIT_SPELLCAST_CHANNEL_STOP", "target")
assert(cast.hidden and not cast.scripts.OnUpdate)
state.casts.target = {kind = "cast", name = "Changed", start = 101000, finish = 106000}
target.scripts.OnEvent(target, "PLAYER_TARGET_CHANGED")
assert(not cast.hidden and cast.label.text == "Changed")
cast.scripts.OnEvent(cast, "UNIT_SPELLCAST_STOP", "other")
assert(not cast.hidden)
local castSetting
for _, setting in ipairs(engine.modules.AuroFrames.options.settings) do
    if setting.label == "Show cast bars" then castSetting = setting end
end
assert(castSetting)
state.combat = true
castSetting.set(false)
assert(not cast.hidden)
state.combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(cast.hidden and next(cast.events) == nil)
castSetting.set(true)
assert(not cast.hidden and cast.events.UNIT_SPELLCAST_START == "target")
state.casts.target = nil
cast.scripts.OnEvent(cast, "UNIT_SPELLCAST_STOP", "target")
assert(player.health.color[1] == 0.1 and player.health.color[3] == 0.9)
assert(target.health.color[1] == 0.9 and target.health.color[2] == 0.1)
assert(player.power.color[1] == 0.8 and player.power.color[2] == 0.2)
assert(target.label.text == "First")
engine:SelectOptionsPage("AuroFrames")
assert(options.page:IsShown() and options.page.rows[7].setting.label == "Width")
local width, height = options.page.rows[7].control, options.page.rows[8].control
width:SetValue(1000)
assert(player.width == 400)
width:SetValue(1)
assert(player.width == 150)
state.combat = true
width:SetValue(250)
assert(engine.db.namespaces.AuroFrames.profiles.Default.units.player.width == 250 and player.width == 150)
state.combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(player.width == 250)
height:SetValue(50)
assert(player.height == 50)
local focusToggle = options.page.rows[26].control
assert(options.page.rows[26].setting.label == "Show Focus target frame")
focusToggle:Click()
assert(not env.AuroFramesFocusTarget.watched and player.watched)
focusToggle:Click()
assert(env.AuroFramesFocusTarget.watched)
state.combat = true
focusToggle:Click()
assert(env.AuroFramesFocusTarget.watched)
focusToggle:Click()
state.combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(env.AuroFramesFocusTarget.watched and player.watched)
if arg[1] == "both" then
    engine:SelectOptionsPage("AuroBars")
    local barToggle = options.page.rows[2].control
    assert(barToggle.mark:IsShown())
    barToggle:Click()
    assert(env.ActionButton1.HotKey:GetText() == "SHIFT-1" and player.watched)
    barToggle:Click()
    assert(env.ActionButton1.HotKey:GetText() == "S1")
    engine:SelectOptionsPage("AuroFrames")
    assert(options.page.rows[7].control.value == 250 and options.page.rows[8].control.value == 50)
end
engine:SelectOptionsPage(nil)
assert(options.rows[1].buttons[3]:GetText() == "Hide HP")
options.rows[1].buttons[3]:Click()
assert(options.rows[1].buttons[3]:GetText() == "Show HP" and player.healthText.hidden)
state.combat = true
options.rows[1].buttons[3]:Click()
assert(options.rows[1].buttons[3]:GetText() == "Hide HP" and player.healthText.hidden)
state.combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(not player.healthText.hidden and player.healthText.text == "40 / 100")
assert(target.events.UNIT_CONNECTION == "target")
state.dead = true
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.healthText.text == "Dead")
state.ghost = true
target.scripts.OnEvent(target, "UNIT_FLAGS", "target")
assert(target.healthText.text == "Ghost")
state.disconnected = true
target.scripts.OnEvent(target, "UNIT_CONNECTION", "target")
assert(target.healthText.text == "Offline")
state.disconnected, state.ghost, state.dead, state.feign = nil, nil, nil, true
target.scripts.OnEvent(target, "UNIT_FLAGS", "target")
assert(target.healthText.text == "Feign Death")
state.feign, state.connected, state.dead = nil, secretHealth, secretHealth
target.scripts.OnEvent(target, "UNIT_CONNECTION", "target")
assert(target.healthText.text == "40 / 100")
state.connected, state.dead = nil, nil
options.rows[1].buttons[3]:Click()
assert(target.healthText.hidden)
state.dead = true
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(not target.healthText.hidden and target.healthText.text == "Dead")
state.dead = nil
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.healthText.hidden)
options.rows[1].buttons[3]:Click()
assert(not target.healthText.hidden and target.healthText.text == "40 / 100")
target.scripts.OnEnter(target)
assert(env.GameTooltip.owner == target and env.GameTooltip.unit == "target" and env.GameTooltip.visible)
player.scripts.OnLeave(player)
assert(env.GameTooltip.visible)
target.scripts.OnHide(target)
assert(not env.GameTooltip.visible)
options.rows[1].buttons[2]:Click()
assert(options.rows[1].buttons[2]:GetText() == "Lock")
assert(controls[2].label() == "Lock")
assert(#movers == 6 and not movers[1].hidden and movers[1].key == "player")
assert(movers[1].width == 250 and movers[1].height == 50)
local focusTarget = env.AuroFramesFocusTarget
assert(focusTarget.watched and focusTarget.attributes.unit == "focustarget")
assert(focusTarget.events.UNIT_TARGET == "focus" and focusTarget.events.PLAYER_FOCUS_CHANGED)
state.names.focustarget = "Focus target"
focusTarget.scripts.OnEvent(focusTarget, "UNIT_TARGET", "focus")
assert(focusTarget.label.text == "Focus target")
local mover = movers[1]
mover.scripts.OnDragStart(mover)
assert(mover.moving)
mover.centerX, mover.centerY = 610, 245
mover.scripts.OnDragStop(mover)
local positions = engine.db.namespaces.AuroFrames.profiles.Default.positions
assert(positions.player.x == 110 and positions.player.y == -55)
assert(player.point[4] == 110 and player.point[5] == -55)
env.SlashCmdList.AUROENGINE("frames lock")
assert(mover.hidden)
env.SlashCmdList.AUROENGINE("frames disable")
env.SlashCmdList.AUROENGINE("frames enable")
assert(player.point[4] == 110 and player.point[5] == -55)
env.SlashCmdList.AUROENGINE("frames unlock")
mover.scripts.OnDragStart(mover)
mover.centerX, mover.centerY = 650, 200
state.combat = true
for _, frame in ipairs(allFrames) do
    if frame.events.PLAYER_REGEN_DISABLED then frame.scripts.OnEvent(frame, "PLAYER_REGEN_DISABLED") end
end
-- Combat closes the editor and discards the unfinished drag (EverSuit behavior).
assert(mover.hidden and not mover.moving and positions.player.x == 110)
assert(player.point[4] == 110 and player.point[5] == -55)
assert(not engine.Layout:IsUnlocked())
state.combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
for _, frame in ipairs(allFrames) do
    if frame.events.PLAYER_REGEN_ENABLED and frame ~= events then
        frame.scripts.OnEvent(frame, "PLAYER_REGEN_ENABLED")
    end
end
assert(mover.hidden and player.point[4] == 110 and player.point[5] == -55)
env.SlashCmdList.AUROENGINE("frames unlock")
assert(not mover.hidden)
-- Unit frames follow the shared skin and repaint when it changes.
local surface = engine.Skin.colors.surface
local function fillColor(frame)
    for _, texture in ipairs(frame.textures) do
        if texture.layer == "BACKGROUND" then return texture.colorTexture end
    end
end
assert(fillColor(player)[1] == surface[1] and fillColor(player)[4] == surface[4])
assert(engine.Skin:Set("palette", "forest"))
assert(fillColor(player)[1] == 0.045 and fillColor(player)[2] == 0.075)
assert(engine.Skin:Set("opacity", 0.5) and fillColor(player)[4] == 0.5)
assert(not engine.Skin:Set("palette", "neon") and engine.Skin:Get("palette") == "forest")
mover.scripts.OnDragStart(mover)
mover.centerX, mover.centerY = 700, 100
env.SlashCmdList.AUROENGINE("frames reset")
assert(positions.player.x == -230 and positions.player.y == -140)
assert(player.point[4] == -230 and player.point[5] == -140)
env.SlashCmdList.AUROENGINE("frames lock")
state.names.target = "Second"
target.scripts.OnEvent(target, "PLAYER_TARGET_CHANGED")
assert(target.label.text == "Second")
state.failHealth = true
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.health.alpha == 0 and target.healthText.text == "?" and #state.errors == 1)
state.failHealth = false
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.health.alpha == 1 and target.health.value == 40 and target.healthText.text == "40 / 100")
state.combat = true
options.rows[1].buttons[1]:Click()
assert(options.rows[1].buttons[1]:GetText() == "Enable")
assert(player.watched and events.events.PLAYER_REGEN_ENABLED)
state.combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(not player.watched and player.hidden and next(player.events) == nil)
assert(not env.PlayerFrame.hidden and not env.TargetFrame.hidden)
if arg[1] == "both" then assert(env.ActionButton1.HotKey:GetText() == "S1") end
state.failUnitEvent = "UNIT_HEALTH"
env.SlashCmdList.AUROENGINE("frames enable")
assert(player.watched and player.events.UNIT_HEALTH == true)
assert(#state.errors == 2 and state.errors[2]:find("unfiltered", 1, true))
state.names.player = "Changed"
player.scripts.OnEvent(player, "UNIT_HEALTH", "target")
assert(player.label.text == "player")
player.scripts.OnEvent(player, "UNIT_HEALTH", "player")
assert(player.label.text == "Changed")
state.secretHealth = true
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.health.value == secretHealth and target.healthText.formatArguments[1] == secretHealth)
state.secretHealth = false
target.healthText.failFormat = true
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.health.alpha == 1 and target.healthText.text == "?")
assert(#state.errors == 3 and state.errors[3]:find("health text", 1, true))
target.healthText.failFormat = false
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.healthText.text == "40 / 100")
state.denied = true
target.scripts.OnEvent(target, "UNIT_FLAGS", "target")
assert(target.health.color[1] == 0.5 and target.health.color[2] == 0.5)
state.denied = false
state.class, state.reaction, state.powerType = secretHealth, secretHealth, secretHealth
player.scripts.OnEvent(player, "UNIT_DISPLAYPOWER", "player")
assert(player.health.color[1] == 0.2 and player.health.color[2] == 0.55)
assert(player.power.color[1] == 0 and player.power.color[3] == 1)
state.class, state.reaction, state.powerType = nil, nil, nil
player.scripts.OnEvent(player, "UNIT_FACTION", "player")
assert(player.health.color[1] == 0.1 and player.power.color[1] == 0.8)
local sprite = target.raidTarget.SetSpriteSheetCell
target.raidTarget.SetSpriteSheetCell = false
state.markers.target = 8
target.scripts.OnEvent(target, "RAID_TARGET_UPDATE")
assert(not target.raidTarget.hidden and target.raidTarget.texCoord[1] == 0.75)
state.markers.target = secretHealth
target.scripts.OnEvent(target, "RAID_TARGET_UPDATE")
target.scripts.OnEvent(target, "RAID_TARGET_UPDATE")
assert(target.raidTarget.hidden and #state.errors == 4 and state.errors[4]:find("restricted raid target", 1, true))
target.raidTarget.SetSpriteSheetCell = sprite
state.failMarker = true
target.scripts.OnEvent(target, "RAID_TARGET_UPDATE")
target.scripts.OnEvent(target, "RAID_TARGET_UPDATE")
assert(target.raidTarget.hidden and #state.errors == 5 and state.errors[5]:find("raid target update failed", 1, true))
state.failMarker, state.markers.target = nil, nil
target.scripts.OnEvent(target, "RAID_TARGET_UPDATE")
state.casts.target = {kind = "cast", name = "Secret", start = secretHealth, finish = secretHealth,
    blocked = secretHealth}
cast.scripts.OnEvent(cast, "UNIT_SPELLCAST_START", "target")
assert(not cast.hidden and cast.time.text == "?" and cast.shield.text == "?")
assert(#state.errors == 6 and state.errors[6]:find("cast progress", 1, true))
local duration = { GetRemainingDuration = function() return 2.5 end }
env.Enum = { StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 } }
env.UnitCastingDuration = function() return duration end
cast.SetTimerDuration = function(self, value, _, direction)
    self.timer, self.direction = value, direction
end
cast.scripts.OnEvent(cast, "UNIT_SPELLCAST_START", "target")
assert(cast.timer == duration and cast.direction == 0 and cast.time.text == "2.5")
env.UnitCastingDuration = function() return secretHealth end
cast.scripts.OnEvent(cast, "UNIT_SPELLCAST_START", "target")
assert(cast.timer == secretHealth and cast.time.text == "?" and not cast.scripts.OnUpdate)
state.casts.target = nil
cast.scripts.OnEvent(cast, "UNIT_SPELLCAST_STOP", "target")
if arg[1] == "both" then
    env.SlashCmdList.AUROENGINE("bars disable")
    assert(env.ActionButton1.HotKey:GetText() == "SHIFT-1" and player.watched)
end
positions.player.x, positions.player.y = 42, -24
engine.db.namespaces.AuroFrames.profiles.Default.showHealthText = false
markerSetting.set(false)
castSetting.set(false)
local saved = env.AuroEngineDB
local reloadedEngine, reloadedFrames = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", reloadedEngine)
end
load("AuroFrames/Frame.lua", "AuroFrames", reloadedFrames)
load("AuroFrames/Color.lua", "AuroFrames", reloadedFrames)
load("AuroFrames/Cast.lua", "AuroFrames", reloadedFrames)
load("AuroFrames/Core.lua", "AuroFrames", reloadedFrames)
local reloadEvents = reloadedEngine.events
reloadEvents.scripts.OnEvent(reloadEvents, "ADDON_LOADED", "AuroEngine")
reloadEvents.scripts.OnEvent(reloadEvents, "PLAYER_LOGIN")
assert(env.AuroEngineDB == saved)
assert(env.AuroFramesPlayer.point[4] == 42 and env.AuroFramesPlayer.point[5] == -24)
assert(env.AuroFramesPlayer.healthText.hidden)
assert(env.AuroFramesPlayer.raidTarget.hidden and not saved.namespaces.AuroFrames.profiles.Default.showRaidTarget)
assert(env.AuroFramesPlayer.castBar.hidden and not saved.namespaces.AuroFrames.profiles.Default.showCastBars)
assert(env.AuroFramesPlayer.width == 250 and env.AuroFramesPlayer.height == 50)
local savedSettings = saved.namespaces.AuroFrames.profiles.Default
savedSettings.units.player.width = 401
local valid, failure = pcall(reloadedEngine.modules.AuroFrames.options.setup, savedSettings)
assert(not valid and tostring(failure):find("invalid saved dimensions", 1, true))
savedSettings.units.player.width = 250

-- Profiles switch live: a new profile shows default sizes and positions, and
-- switching back restores the saved ones.
local created, why = reloadedEngine:CreateProfile("Second")
assert(created, why)
assert(reloadedEngine.profileName == "Second")
-- The new profile starts with the preview off, as a new install would.
assert(not reloadedEngine:IsModuleEnabled("AuroFrames") and not reloadedEngine.modules.AuroFrames.active)
env.SlashCmdList.AUROENGINE("frames enable")
assert(env.AuroFramesPlayer.width == 200 and env.AuroFramesPlayer.height == 36)
assert(not env.AuroFramesPlayer.healthText.hidden and env.AuroFramesPlayer.point[4] ~= 42)
assert(reloadedEngine:SetProfile("Default"))
assert(env.AuroFramesPlayer.width == 250 and env.AuroFramesPlayer.point[4] == 42)
assert(env.AuroFramesPlayer.healthText.hidden)
state.combat = true
assert(not reloadedEngine:SetProfile("Second") and env.AuroFramesPlayer.width == 250)
state.combat = false

-- Settings saved by version 1 kept the on/off flag in AuroFrames' own data; it
-- moves to the engine's per-profile module state.
assert(reloadedEngine:SetProfile("Default"))
local oldFrames = saved.namespaces.AuroFrames.profiles.Default
oldFrames._version, oldFrames.enabled = 1, true
saved.profiles.Default.modules.AuroFrames = nil
local migratedEngine, migratedFrames = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", migratedEngine)
end
for _, file in ipairs({ "Frame", "Color", "Cast", "Core" }) do
    load("AuroFrames/" .. file .. ".lua", "AuroFrames", migratedFrames)
end
migratedEngine.events.scripts.OnEvent(migratedEngine.events, "ADDON_LOADED", "AuroEngine")
migratedEngine.events.scripts.OnEvent(migratedEngine.events, "PLAYER_LOGIN")
assert(migratedEngine.modules.AuroFrames.status == "ready" and migratedEngine.modules.AuroFrames.active)
assert(oldFrames._version == 2 and oldFrames.enabled == nil)
assert(saved.profiles.Default.modules.AuroFrames == true)
print("AuroFrames: preview, movers, reload persistence and combat deferral passed")

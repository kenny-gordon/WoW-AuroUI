-- M13: AuroPlates. Overlays on Blizzard's nameplates (their own frames on
-- the plate's base frame), Blizzard's replaced parts faded and given back
-- (per unit, per pooled unit frame, and on turning off), skipped plates
-- (your own, widget-only, soft-interact), colors (class, tapped, role-aware
-- threat with its hidden-value fallbacks, off-tank, gradient, reaction),
-- target, focus, size and opacity, mouseover, name-only plates and NPC
-- titles, level badges and PvP classification, quest markers, the execute
-- line and tint, the targeting-you outline, cast bar styles, prediction,
-- Blizzard's nameplate settings, commands, repair and profiles.
--
-- Blizzard frames are guarded: a field written onto one fails the test.
-- Usage: lua dev/tests/plates.lua
local unpack = table.unpack or unpack
local client = dofile("dev/tests/support/client.lua")

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
local secret = setmetatable({}, { __tostring = function() return "secret" end })
local state = {
    combat = false, errors = {}, output = {}, writes = {}, timers = {}, now = 100, role = "NONE",
    alias = {}, cvars = {}, bitfield = {}, markers = {}, quests = {}, titles = {}, pvp = {}, widgetsOnly = {},
    tooltipCalls = 0,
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
    NewTicker = function(_, fn) local t = timer(fn); t.ticker = true; return t end,
}
local function runTimers()
    for _ = 1, 50 do
        local due = state.timers
        if #due == 0 then return end
        state.timers = {}
        for _, t in ipairs(due) do
            if t.ticker and not t.cancelled then state.timers[#state.timers + 1] = t end
            if not t.cancelled and not t.ticker then t.fn() end
        end
        local onlyTickers = true
        for _, t in ipairs(state.timers) do onlyTickers = onlyTickers and t.ticker end
        if onlyTickers then return end
    end
end
local function tick()
    for _, t in ipairs(state.timers) do
        if t.ticker and not t.cancelled then t.fn() end
    end
end
local function ticking()
    for _, t in ipairs(state.timers) do
        if t.ticker and not t.cancelled then return true end
    end
    return false
end

-- Units ---------------------------------------------------------------------------------------------
-- nameplate1 an elite ogre you are fighting, nameplate2 a friendly priest,
-- nameplate3 you, nameplate4 a widget-only plate, nameplate5 a soft-interact
-- object, nameplate6 an idle wolf.

local units = {
    nameplate1 = { name = "Ogre Brute", attack = true, friend = false, level = 62, classification = "elite",
        combat = true, health = 80, reaction = 2, guid = "Creature-1", threat = { false, 0 } },
    nameplate2 = { name = "Ally Priest", attack = false, friend = true, player = true, class = "PRIEST", level = 60,
        combat = false, health = 50, reaction = 5, guid = "Player-2" },
    nameplate3 = { name = "Test Character", attack = false, friend = true, player = true, class = "MAGE", level = 60,
        combat = false, health = 100, reaction = 5, guid = "Player-3" },
    nameplate4 = { name = "Cart", attack = false, friend = true, level = 1, health = 100, reaction = 4, guid = "Vehicle-4" },
    nameplate5 = { name = "Mailbox", attack = false, friend = true, level = 1, health = 100, reaction = 4, guid = "Object-5" },
    nameplate6 = { name = "Grey Wolf", attack = true, friend = false, level = 58, classification = "normal",
        combat = false, health = 100, reaction = 2, guid = "Creature-6", threat = { false, 0 } },
}
state.alias.player = "nameplate3"
state.alias.softinteract = "nameplate5"
state.widgetsOnly.nameplate4 = true
local function resolve(token)
    if type(token) ~= "string" then return nil end
    if units[token] then return token end
    local base = token:match("^(nameplate%d+)target$")
    if base then return units[base] and resolve(units[base].target) end
    return state.alias[token]
end
local function unit(token) return units[resolve(token) or ""] end
local function field(token, key)
    local u = unit(token)
    if u then return u[key] end
end
env.UnitExists = function(token) return unit(token) ~= nil end
env.UnitIsUnit = function(a, b)
    local x, y = resolve(a), resolve(b)
    if (a == "target" or b == "target") and state.targetSecret then return secret end
    return x ~= nil and x == y
end
env.UnitCanAttack = function(_, token) return field(token, "attack") == true end
env.UnitIsFriend = function(_, token) return field(token, "friend") == true end
env.UnitIsPlayer = function(token) return field(token, "player") == true end
env.UnitClass = function(token) local class = field(token, "class"); return class, class end
env.UnitLevel = function(token) return field(token, "level") end
env.UnitClassification = function(token) return field(token, "classification") or "normal" end
env.UnitAffectingCombat = function(token) return field(token, "combat") == true end
env.UnitHealth = function(token) return field(token, "health") end
env.UnitHealthMax = function() return 100 end
env.UnitReaction = function(token) return field(token, "reaction") end
env.UnitIsTapDenied = function(token) return field(token, "tapped") == true end
env.UnitPlayerControlled = function(token) return field(token, "pet") == true or field(token, "player") == true end
env.UnitGUID = function(token) return field(token, "guid") end
env.UnitName = function(token) return field(token, "name") end
env.GetUnitName = function(token) return field(token, "name") end
env.UnitIsDeadOrGhost = function() return false end
env.UnitIsConnected = function() return true end
env.UnitGroupRolesAssigned = function(token)
    if token == "player" then return state.role end
    return field(token, "role") or "NONE"
end
env.UnitDetailedThreatSituation = function(_, token)
    if token == "target" and state.targetThreat then return true, state.targetThreat end
    local threat = field(token, "threat")
    if not threat then return nil end
    return threat[1], threat[2]
end
env.UnitThreatSituation = function(_, token)
    local threat = field(token, "threat")
    return threat and threat[3]
end
env.UnitNameplateShowsWidgetsOnly = function(token) return state.widgetsOnly[token] == true end
env.C_AddOns = { IsAddOnLoaded = function() return false end }
env.UnitIsQuestBoss = function(token) return state.quests[token] == true end
env.C_QuestLog = { UnitIsRelatedToActiveQuest = function() return false end }
env.C_TooltipInfo = { GetUnit = function(token)
    state.tooltipCalls = state.tooltipCalls + 1
    local title = state.titles[resolve(token) or ""]
    return { lines = { { leftText = field(token, "name") }, title and { leftText = title } or nil } }
end }
env.GetRaidTargetIndex = function(token) return state.markers[resolve(token) or ""] end
env.GetCreatureDifficultyColor = function(level) return { r = level > 60 and 1 or 0.2, g = 0.5, b = 0 } end
env.UnitCastingInfo = function() return nil end
env.UnitChannelInfo = function() return nil end
env.UnitGetIncomingHeals = function() return 0 end
env.UnitGetTotalAbsorbs = function() return 0 end
env.UnitGetTotalHealAbsorbs = function() return 0 end
env.GetUnitTotalModifiedMaxHealthPercent = function() return 0 end
env.RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
env.FACTION_BAR_COLORS = { [2] = { r = 1, g = 0.1, b = 0.1 }, [4] = { r = 1, g = 1, b = 0 },
    [5] = { r = 0.1, g = 1, b = 0.1 } }
env.Enum = { NamePlateThreatDisplay = { None = 0, Progressive = 1, Flash = 2, HealthBarColor = 3 },
    NamePlateStackType = { None = 0, Enemy = 1, Friendly = 2 } }
env.C_CVar = {
    GetCVar = function(name) return state.cvars[name] end,
    SetCVar = function(name, value) state.cvars[name] = value end,
    GetCVarBitfield = function(name, index) return state.bitfield[name .. ":" .. index] end,
    SetCVarBitfield = function(name, index, value) state.bitfield[name .. ":" .. index] = value end,
}
state.cvars.nameplateShowEnemies = "1"
state.cvars.nameplateMinScale = "0.8"
state.cvars.nameplateOverlapV = "1.1"
state.bitfield["nameplateThreatDisplay:1"] = true

-- Client colors and curves: a curve's color is the point at or below the
-- unit's health fraction (state.curveFraction while health is hidden).
local function color(r, g, b, a)
    return { r = r, g = g, b = b, a = a or 1, GetRGB = function(self) return self.r, self.g, self.b end,
        GetRGBA = function(self) return self.r, self.g, self.b, self.a end }
end
env.CreateColor = color
env.C_CurveUtil = { CreateColorCurve = function()
    local curve = { points = {} }
    function curve:AddPoint(x, c) self.points[#self.points + 1] = { x, c } end
    return curve
end }
env.UnitHealthPercent = function(token, _, curve)
    local health = field(token, "health")
    local fraction = health == secret and state.curveFraction or health / 100
    if type(curve) ~= "table" then return fraction * 100 end
    local chosen = curve.points[1][2]
    for _, point in ipairs(curve.points) do
        if point[1] <= fraction + 1e-9 then chosen = point[2] end
    end
    return chosen
end

local created = client.install(env)
-- The client's aura container (as in auras.lua).
state.containers = {}
local createFrame = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local frame = createFrame(kind, name, parent, template)
    if kind ~= "AuraContainer" then return frame end
    frame.groups, frame.layouts = {}, {}
    function frame:SetUnit(token) self.auraUnit = token end
    function frame:AddAuraGroup(key, filter, opts)
        if state.refuseFilter and filter:find(state.refuseFilter, 1, true) then error("bad filter") end
        self.groups[key] = { filter = filter, opts = opts }
    end
    function frame:SetFlowLayoutAnchorPoint(point) self.flowAnchor = point end
    function frame:SetFlowLayoutGrowthDirection(a, b) self.growth = { a, b } end
    function frame:SetFlowLayoutMaximumLineSize(size) self.lineSize = size end
    function frame:SetAuraGroupLayout(key, layout) self.layouts[key] = layout end
    state.containers[#state.containers + 1] = frame
    return frame
end
env.AuraContainerSortMethod = { Expiration = "expiration", Name = "name", AuraInstanceIDOnly = "id" }
env.AuraContainerSortDirection = { Normal = "normal", Reverse = "reverse" }
env.AnchorUtil = { FlowDirection = { Left = "left", Right = "right", Down = "down", Up = "up" } }
env.Enum.CustomAuraButtonDispelTypeTextureStyle = { PreserveAsset = 1 }
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.LibStub = function(name, silent)
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function(value) return value == secret end } }
end
client.methods.SetWordWrap = function() end
client.methods.SetAlpha = function(self, value) self.alpha = value end
client.methods.GetAlpha = function(self) return self.alpha or 1 end
client.methods.SetIgnoreParentScale = function(self, value) self.ignoreParentScale = value end
client.methods.SetFormattedText = function(self, format, ...)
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
client.methods.GetStatusBarTexture = function(self)
    local fill = rawget(self, "fillTexture")
    if not fill then
        fill = client.widget("Texture", nil, self)
        rawset(self, "fillTexture", fill)
    end
    return fill
end
client.methods.SetVertexColorFromBoolean = function(self, flag, yes, no)
    self.fromBoolean = { flag, yes, no }
end
client.methods.SetSpriteSheetCell = function(self, index) self.marker = index end
env.UIParent.scale = 0.8

-- Blizzard's plates ------------------------------------------------------------------------------------

local mockFields = { rotation = true, thickness = true, startPoint = true, endPoint = true, parent = true, hidden = true, points = true, point = true, events = true, scripts = true,
    width = true, height = true, scale = true, alpha = true, level = true, text = true, strata = true,
    texture = true, allPoints = true, enabled = true, font = true, textColor = true, vertexColor = true,
    colorTexture = true, texCoord = true, attributes = true }
local function guard(frame, label)
    local base = getmetatable(frame)
    setmetatable(frame, { __index = base.__index, __newindex = function(t, key, value)
        if not mockFields[key] then state.writes[#state.writes + 1] = label .. "." .. tostring(key) end
        rawset(t, key, value)
    end })
    return frame
end
local function noWrites(where)
    assert(#state.writes == 0, where .. ": AuroPlates wrote to a Blizzard frame: " .. table.concat(state.writes, ", "))
end

local PARTS = { "HealthBarsContainer", "name", "LevelFrame", "PlayerLevelDiffFrame", "RaidTargetFrame",
    "ClassificationFrame", "CastBarsContainer", "AurasFrame", "WidgetContainer", "SoftTargetFrame" }
local AURA_LISTS = { "DebuffListFrame", "BuffListFrame", "CrowdControlListFrame", "LossOfControlFrame" }
local function unitFrame(label)
    local frame = client.widget("Button", nil, nil)
    for _, key in ipairs(PARTS) do
        local part = client.widget(key == "name" and "FontString" or "Frame", nil, frame)
        rawset(frame, key, part)
    end
    local token
    rawset(frame.ClassificationFrame, "ShouldShowPvPClassificationIndicator", function()
        return state.pvp[token] == true
    end)
    rawset(frame, "setToken", function(value) token = value end)
    for _, key in ipairs(AURA_LISTS) do
        rawset(frame.AurasFrame, key, guard(client.widget("Frame", nil, frame.AurasFrame), label .. ".AurasFrame." .. key))
    end
    for _, key in ipairs(PARTS) do guard(frame[key], label .. "." .. key) end
    return guard(frame, label)
end
state.plates = {}
local function plate(token, frame)
    local base = client.widget("Frame", nil, env.UIParent)
    rawset(base, "UnitFrame", frame or unitFrame("UnitFrame:" .. token))
    rawset(base, "namePlateUnitToken", token)
    base.UnitFrame.parent = base
    base.UnitFrame.setToken(token)
    state.plates[token] = guard(base, "NamePlate:" .. token)
    return base
end
for i = 1, 6 do plate("nameplate" .. i) end
env.C_NamePlate = {
    GetNamePlateForUnit = function(token) return state.plates[token] end,
    GetNamePlates = function()
        local list = {}
        for i = 1, 9 do
            if state.plates["nameplate" .. i] then list[#list + 1] = state.plates["nameplate" .. i] end
        end
        return list
    end,
}

-- AuroEngine and AuroPlates ---------------------------------------------------------------------------------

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
local engine, plates = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
env.AuroEngine = env.AuroEngine or engine
for _, file in ipairs({ "Color", "Units", "Native", "Plate", "Core" }) do
    load("AuroPlates/" .. file .. ".lua", "AuroPlates", plates)
end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
-- Flat first (Aurochs, the default, is tested on its own below).
assert(engine.Appearance:Set(nil, "theme", "flat"))
runTimers()
local function fire(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
    runTimers()
end
local function set(key, value)
    local ok, failure = engine:SetOption("AuroPlates", key, value)
    assert(ok, failure)
    runTimers()
end
local function hasOutput(fragment)
    for _, line in ipairs(state.output) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end
local function command(text) env.SlashCmdList.AUROENGINE("plates " .. text) runTimers() end
local function setting(label)
    for _, entry in ipairs(engine.modules.AuroPlates.options.settings) do
        if entry.label == label then return entry end
    end
    error("no setting " .. label)
end
local function overlay(token) return plates.byUnit[token] end
local function part(token, key) return state.plates[token].UnitFrame[key] end
local function alpha(token, key) return part(token, key):GetAlpha() end
local function close(a, b) return math.abs(a - b) < 1e-6 end
local function barColor(token) return overlay(token).health.barColor end
local function roles(frame) return engine.Skin:GetRoles(frame) end

-- Off ----------------------------------------------------------------------------------------------------

assert(#state.errors == 0, state.errors[1])
assert(env.AuroPlates == plates and plates.db, "AuroPlates is set up")
assert(not engine:IsModuleEnabled("AuroPlates"), "off until turned on")
assert(next(plates.byUnit) == nil, "no overlays while off")
fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(next(plates.byUnit) == nil and alpha("nameplate1", "HealthBarsContainer") == 1, "events are not heard while off")
plates:Attach("nameplate1")
assert(next(plates.byUnit) == nil, "nothing attaches while off")

-- On: overlays on the visible plates (PLT-01) ----------------------------------------------------------------

part("nameplate1", "name"):SetAlpha(0.7) -- Blizzard's own alpha comes back as it was.
assert(engine:SetModuleEnabled("AuroPlates", true))
runTimers()
assert(#state.errors == 0, state.errors[1])
assert(plates.active, "on")
local selfTest = dofile("dev/tests/support/selftest.lua")
assert(selfTest(engine, "AuroPlates"):find("^pass %d+ nameplates are styled%.$"), selfTest(engine, "AuroPlates"))
local ogre, priest = overlay("nameplate1"), overlay("nameplate2")
assert(ogre and ogre.active and priest and priest.active, "an overlay on each plate")
assert(ogre.parent == state.plates.nameplate1 and plates.overlays[state.plates.nameplate1] == ogre,
    "the overlay is AuroPlates' own frame on the base, found through a weak table")
assert(not ogre.hidden, "shown")
for _, key in ipairs({ "HealthBarsContainer", "name", "LevelFrame", "RaidTargetFrame", "ClassificationFrame",
    "CastBarsContainer", "PlayerLevelDiffFrame" }) do
    assert(alpha("nameplate1", key) == 0, key .. " faded")
end
for _, key in ipairs({ "AurasFrame", "WidgetContainer", "SoftTargetFrame" }) do
    assert(alpha("nameplate1", key) == 1, key .. " kept (PLT-12)")
end
assert(plates.recorded[part("nameplate1", "name")] == 0.7, "the old alpha is recorded")
-- Your own plate, widget-only plates and soft-interact objects stay Blizzard's.
for _, token in ipairs({ "nameplate3", "nameplate4", "nameplate5" }) do
    assert(not (overlay(token) and overlay(token).active), token .. " stays Blizzard's")
    assert(alpha(token, "HealthBarsContainer") == 1 and alpha(token, "name") == 1, token .. " untouched")
end
-- Pinned to UIParent's scale, so the 1px border never vanishes.
assert(ogre.ignoreParentScale == true and ogre.scale == 0.8, "the overlay keeps UIParent's scale")
assert(ogre.points[1][1] == "CENTER" and ogre.points[1][2] == part("nameplate1", "HealthBarsContainer"),
    "centred on Blizzard's health bar")
assert(ogre.width == 110 and ogre.height == 10, "default size: " .. tostring(ogre.width))
assert(ogre.nameText.text == "Ogre Brute", "name")
assert(ogre.health.value == 80 and ogre.health.maximum == 100, "health")
assert(ogre.valueText.hidden, "no health text by default")
noWrites("on")

-- Colors (PLT-03) -------------------------------------------------------------------------------------------

-- A friendly player: class color. An enemy NPC with no threat: reaction.
local r, g, b = unpack(barColor("nameplate2"))
assert(r == 1 and g == 1 and b == 1, "priest class color")
r, g, b = unpack(barColor("nameplate1"))
assert(r == 1 and g == 0.1 and b == 0.1 and ogre.colorState == "reaction", "reaction: " .. tostring(ogre.colorState))
-- Damage role: pulling aggro is red, high threat yellow.
units.nameplate1.threat = { true, 3 }
fire("UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(ogre.colorState == "aggro", "damage holding aggro")
units.nameplate1.threat = { false, 1 }
fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
assert(ogre.colorState == "warning", "high threat")
-- Tank role (assigned): green holding, red lost, purple when another tank holds it.
state.role = "TANK"
fire("PLAYER_ROLES_ASSIGNED")
assert(plates:PlayerRole() == "tank")
units.nameplate1.threat = { true, 3 }
fire("UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(ogre.colorState == "secure", "tank holding aggro")
units.nameplate1.threat = { false, 0 }
fire("UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(ogre.colorState == "aggro", "tank lost aggro")
units.cotank = { name = "Other Tank", role = "TANK", friend = true, player = true }
units.nameplate1.target = "cotank"
fire("UNIT_TARGET", "nameplate1")
assert(ogre.colorState == "offTank", "held by another tank: " .. tostring(ogre.colorState))
set("offTankColor", false)
assert(ogre.colorState == "aggro", "off-tank color off")
set("offTankColor", true)
-- A manual role wins over the assigned one.
set("threatRole", "damage")
assert(plates:PlayerRole() == "damage" and ogre.colorState == "reaction", "manual damage role")
set("threatRole", "auto")
-- Encounters hide detailed threat: the plain status stays readable...
units.nameplate1.threat = { secret, secret, 3 }
fire("UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(ogre.colorState == "secure", "UnitThreatSituation fallback: " .. tostring(ogre.colorState))
-- ...and so does the same unit read through "target"...
units.nameplate1.threat = { secret, secret, nil }
state.alias.target = "nameplate1"
state.targetThreat = 2
fire("UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(ogre.colorState == "losing", "the target fallback: " .. tostring(ogre.colorState))
state.targetThreat, state.alias.target = nil, nil
-- ...a readable tanking flag still picks the tanking color...
units.nameplate1.threat = { true, secret, nil }
fire("UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
assert(ogre.colorState == "secure", "the readable tanking flag: " .. tostring(ogre.colorState))
units.nameplate1.threat = { secret, secret, nil }
-- ...and with nothing readable the client draws the hidden tanking flag.
fire("UNIT_THREAT_SITUATION_UPDATE", "nameplate1")
local fill = ogre.health:GetStatusBarTexture()
assert(ogre.colorState == "threatHidden" and fill.fromBoolean and fill.fromBoolean[1] == secret,
    "the client draws the hidden flag: " .. tostring(ogre.colorState))
assert(fill.fromBoolean[2].g == 0.80 and fill.fromBoolean[3].r == 1, "tank green when tanking, reaction otherwise")
-- Threat colors off: reaction.
command("threat")
assert(not plates.db.threatColor and ogre.colorState == "reaction" and hasOutput("threat colors off"))
command("threat")
assert(plates.db.threatColor)
units.nameplate1.threat = { false, 0 }
state.role = "NONE"
fire("GROUP_ROSTER_UPDATE")
assert(plates:PlayerRole() == "damage")
-- Tapped grey; editable colors.
units.nameplate1.tapped = true
fire("UNIT_FLAGS", "nameplate1")
assert(ogre.colorState == "tapped" and barColor("nameplate1")[1] == 0.5)
set("threatColors.tapped", { 0.3, 0.3, 0.4 })
assert(barColor("nameplate1")[3] == 0.4, "an edited color applies at once")
set("tappedColor", false)
assert(ogre.colorState == "reaction", "tapped grey off")
set("tappedColor", true)
units.nameplate1.tapped = false
-- Health gradient (PLT-04): readable, then hidden health drawn by the client.
set("healthGradient", true)
fire("UNIT_HEALTH", "nameplate1")
assert(ogre.colorState == "gradient", "gradient")
units.nameplate1.health, state.curveFraction = secret, 0.2
fire("UNIT_HEALTH", "nameplate1")
assert(ogre.colorState == "gradientHidden" and ogre.health.value == secret, "hidden health goes to the bar as it is")
r = unpack(barColor("nameplate1"))
assert(r ~= nil, "the client painted the gradient")
units.nameplate1.health = 80
set("healthGradient", false)
-- Name color: white, or class and reaction.
assert(ogre.nameText.textColor[1] == 1 and ogre.nameText.textColor[2] == 1, "white names")
set("nameColor", "unit")
assert(ogre.nameText.textColor[2] < 1, "a lightened reaction color")
set("nameColor", "white")
noWrites("colors")

-- Target, focus, size and opacity (PLT-02) ----------------------------------------------------------------------

set("targetScale", 1.2)
set("nonTargetAlpha", 0.5)
state.alias.target = "nameplate1"
fire("PLAYER_TARGET_CHANGED")
assert(ogre.isTarget and select(2, roles(ogre)) == "text", "the target's bright border")
assert(close(ogre.width, 110 * 1.2), "the target is larger: " .. tostring(ogre.width))
assert(ogre.alpha == 1 and priest.alpha == 0.5, "other plates fade while you have a target")
assert(ogre.scale == 0.8, "resized, never scaled")
state.alias.focus = "nameplate2"
fire("PLAYER_FOCUS_CHANGED")
assert(select(2, roles(priest)) == "accent", "the focus in the accent")
set("focusHighlight", false)
assert(select(2, roles(priest)) == "border")
-- A hidden target comparison fades nothing and highlights nothing.
state.targetSecret = true
fire("PLAYER_TARGET_CHANGED")
assert(not ogre.isTarget and priest.alpha == 1, "hidden: no fade")
state.targetSecret = nil
state.alias.target, state.alias.focus = nil, nil
fire("PLAYER_TARGET_CHANGED")
assert(priest.alpha == 1 and close(ogre.width, 110), "no target: full opacity, normal size")
-- Sizes per kind: elite enemies, friendly.
set("eliteScale", 1.5)
set("friendlyScale", 0.8)
assert(close(ogre.width, 165) and close(priest.width, 88), "elite and friendly sizes")
set("width", 120)
assert(close(ogre.width, 180), "width follows")
set("eliteScale", 1)
set("friendlyScale", 1)
set("width", 110)

-- Mouseover: the plate under the cursor brightens, polled until the cursor leaves.
state.alias.mouseover = "nameplate1"
fire("UPDATE_MOUSEOVER_UNIT")
assert(not ogre.hover.hidden and plates.mouseover == ogre and ticking(), "mouseover highlight")
state.alias.mouseover = nil
tick()
assert(ogre.hover.hidden and plates.mouseover == nil, "the highlight goes with the cursor")
set("mouseoverHighlight", false)
state.alias.mouseover = "nameplate1"
fire("UPDATE_MOUSEOVER_UNIT")
assert(ogre.hover.hidden, "mouseover highlight off")
state.alias.mouseover = nil
set("mouseoverHighlight", true)
noWrites("target")

-- Targeting you (PLT-09) ------------------------------------------------------------------------------------------

units.nameplate1.target = "player"
fire("UNIT_TARGET", "nameplate1")
assert(not ogre.outline.hidden and ogre.outline.edges[1].colorTexture[1] == 1, "an outline on enemies targeting you")
state.role = "TANK"
fire("PLAYER_ROLES_ASSIGNED")
assert(ogre.outline.hidden, "not for tanks: threat colors show it")
state.role = "NONE"
fire("PLAYER_ROLES_ASSIGNED")
set("targetingMe", false)
assert(ogre.outline.hidden, "outline off")
set("targetingMe", true)
units.nameplate1.target = nil
fire("UNIT_TARGET", "nameplate1")
assert(ogre.outline.hidden)

-- Name-only plates and NPC titles (PLT-10) ---------------------------------------------------------------------------

set("friendlyNameOnly", true)
assert(priest.nameOnly and priest.health.hidden and priest.nameText.points[1][1] == "CENTER", "name-only friendly")
assert(priest.alpha == 1 and not priest.hidden, "the plate still shows its name")
set("friendlyNameOnly", false)
assert(not priest.nameOnly and not priest.health.hidden)
-- Idle enemies: out of combat and not targeted.
state.titles.nameplate6 = "<Pack Leader>"
fire("NAME_PLATE_UNIT_ADDED", "nameplate6")
local wolf = overlay("nameplate6")
assert(wolf.active and not wolf.nameOnly, "idle enemies keep the bar by default")
set("idleEnemyNameOnly", true)
assert(wolf.nameOnly and wolf.idle and not ogre.nameOnly, "an idle wolf is name-only; the fighting ogre is not")
assert(wolf.titleText.text == "<Pack Leader>" and not wolf.titleText.hidden, "its title from the tooltip")
assert(wolf.nameText.textColor[2] < 1, "idle enemies carry their reaction color")
local calls = state.tooltipCalls
plates:Update(wolf)
assert(state.tooltipCalls == calls, "titles are cached by GUID")
units.nameplate6.combat = true
fire("UNIT_FLAGS", "nameplate6")
assert(not wolf.nameOnly and wolf.titleText.hidden, "the bar returns in combat")
units.nameplate6.combat = false
state.alias.target = "nameplate6"
fire("PLAYER_TARGET_CHANGED")
assert(not wolf.nameOnly, "and when targeted")
state.alias.target = nil
fire("PLAYER_TARGET_CHANGED")
assert(wolf.nameOnly)
set("showNpcTitle", false)
assert(wolf.titleText.hidden, "titles off")
set("showNpcTitle", true)
set("idleEnemyNameOnly", false)
noWrites("name-only")

-- Level, classification and quest marker (PLT-05) ---------------------------------------------------------------------


assert(ogre.levelText.text == "62+" and not ogre.levelText.hidden, "level with the elite mark: " .. tostring(ogre.levelText.text))
assert(ogre.levelText.textColor[1] == 1, "difficulty color")
assert(alpha("nameplate1", "PlayerLevelDiffFrame") == 0, "Blizzard's level difference icon goes while ours shows")
set("showLevelBadge", false)
assert(ogre.levelText.hidden and alpha("nameplate1", "PlayerLevelDiffFrame") == 1, "no badge: Blizzard's icon is back")
set("showLevelBadge", true)
-- Honor rank art is Blizzard's to show; then no elite mark of ours.
state.pvp.nameplate1 = true
fire("UNIT_AURA", "nameplate1")
assert(ogre.levelText.text == "62" and alpha("nameplate1", "ClassificationFrame") == 1, "PvP classification kept")
state.pvp.nameplate1 = nil
fire("UNIT_AURA", "nameplate1")
assert(ogre.levelText.text == "62+" and alpha("nameplate1", "ClassificationFrame") == 0)
units.nameplate1.level = -1
fire("UNIT_LEVEL", "nameplate1")
assert(ogre.levelText.text == "??", "a boss")
units.nameplate1.level = 62
fire("UNIT_LEVEL", "nameplate1")
-- The Aurochs theme: a head badge by classification in place of + and R.
assert(ogre.badge.hidden, "no badge in Flat")
assert(engine.Appearance:Set(nil, "theme", "aurochs"))
assert(ogre.levelText.text == "62" and not ogre.badge.hidden and ogre.badge.texture:find("PlateGold$"), "elite: gold")
-- One row above the bar: the name from the left end, the level and the head
-- at the right end, the name stopping short of them.
local headPoint, levelPoint = ogre.badge.points[1], ogre.levelText.points[1]
assert(headPoint[1] == "BOTTOMRIGHT" and headPoint[2] == ogre and headPoint[3] == "TOPRIGHT" and headPoint[4] == 0,
    "the head at the bar's right end")
assert(levelPoint[1] == "BOTTOMRIGHT" and levelPoint[3] == "TOPRIGHT" and levelPoint[4] < -ogre.badge.width,
    "the level left of the head")
local left, right = ogre.nameText.points[1], ogre.nameText.points[2]
assert(left[1] == "BOTTOMLEFT" and left[3] == "TOPLEFT" and left[4] == 0 and right[1] == "BOTTOMRIGHT"
    and right[4] < levelPoint[4] - #ogre.levelText.text * 6, "the name stops short of the level")
assert(left[5] > 1 and left[5] == levelPoint[5], "name and level clear the rim, on one line")
-- Aurochs plates: 2 taller, a fine iron edge, the head sized to the text.
assert(ogre.height == 12 and ogre.width == 130 and engine.Theme:GetEdge(ogre):IsShown(), "taller and wider, with an iron edge")
assert(ogre.badge.width <= 16, "about the text's height, not a plaque")
-- The cast bar wears the same rim, both rims clear; health text at the right end.
local castEdge = ogre.cast and engine.Theme:GetEdge(ogre.cast)
assert(castEdge and castEdge:IsShown(), "the cast bar's rim")
assert(ogre.cast.points[1][5] < -2 * engine.Theme:EdgeRoom(ogre), "the cast bar clears both rims")
assert(ogre.valueText.points[1][1] == "RIGHT", "health text at the right end")
-- The target in Aurochs: the iron turns gold, no white line on it.
state.alias.target = "nameplate1"
fire("PLAYER_TARGET_CHANGED")
do
    local edge = engine.Theme:GetEdge(ogre)
    assert(ogre.isTarget and select(2, roles(ogre)) == "border", "no white border in Aurochs")
    assert(edge.iron[1].colorTexture[2] == engine.Skin.colors.caution[2], "a gold rim")
    state.alias.target = nil
    fire("PLAYER_TARGET_CHANGED")
    assert(edge.iron[2].colorTexture[1] == engine.Theme.IRON_DARK[1], "iron again")
    -- Targeting you: the rim takes the threat colour; no second ring.
    units.nameplate1.target = "player"
    fire("UNIT_TARGET", "nameplate1")
    assert(ogre.outline.hidden and edge.iron[1].colorTexture[1] == 1 and edge.iron[1].colorTexture[3] < 0.5,
        "one ring: the threat rim")
    units.nameplate1.target = nil
    fire("UNIT_TARGET", "nameplate1")
    assert(edge.iron[1].colorTexture[1] == engine.Theme.IRON_LIGHT[1])
end
assert(engine.Appearance:Set(nil, "ironEdges", false) and ogre.height == 10 and not engine.Theme:GetEdge(ogre):IsShown())
assert(engine.Appearance:Set(nil, "ironEdges", true))
for classification, file in pairs({ rare = "PlateSilver$", rareelite = "PlateMixed$", worldboss = "PlateEmber$" }) do
    units.nameplate1.classification = classification
    fire("UNIT_CLASSIFICATION_CHANGED", "nameplate1")
    assert(not ogre.badge.hidden and ogre.badge.texture:find(file), classification)
end
units.nameplate1.classification = "elite"
units.nameplate1.level = -1
fire("UNIT_LEVEL", "nameplate1")
assert(ogre.levelText.text == "??" and ogre.badge.texture:find("PlateEmber$"), "a ?? level is a boss")
units.nameplate1.level = 62
fire("UNIT_LEVEL", "nameplate1")
assert(wolf.badge.hidden, "normal units get none")
state.pvp.nameplate1 = true
fire("UNIT_AURA", "nameplate1")
assert(ogre.badge.hidden, "PvP classification art wins")
state.pvp.nameplate1 = nil
fire("UNIT_AURA", "nameplate1")
assert(engine.Appearance:Set(nil, "theme", "flat"))
assert(ogre.badge.hidden and ogre.levelText.text == "62+", "back to the + mark")
-- Quest objectives.
assert(ogre.quest.hidden)
state.quests.nameplate1 = true
fire("QUEST_LOG_UPDATE")
assert(not ogre.quest.hidden, "quest marker")
set("showQuestMarker", false)
assert(ogre.quest.hidden)
set("showQuestMarker", true)
-- Raid markers.
state.markers.nameplate1 = 8
fire("RAID_TARGET_UPDATE")
assert(not ogre.raidTarget.hidden and ogre.raidTarget.marker == 8, "raid marker")
set("showRaidTarget", false)
assert(ogre.raidTarget.hidden)
set("showRaidTarget", true)

-- Execute (PLT-04) -------------------------------------------------------------------------------------------------

set("executePercent", 20)
assert(not ogre.executeLine.hidden and priest.executeLine.hidden, "an execute line on enemies only")
set("executeColor", true)
assert(ogre.executeTint.hidden, "no tint above the line")
units.nameplate1.health = 15
fire("UNIT_HEALTH", "nameplate1")
assert(not ogre.executeTint.hidden, "tinted in execute range")
units.nameplate1.health, state.curveFraction = secret, 0.1
fire("UNIT_HEALTH", "nameplate1")
assert(not ogre.executeTint.hidden and ogre.executeTint.vertexColor[4] == 1, "hidden health: the client's curve shows it")
state.curveFraction = 0.9
fire("UNIT_HEALTH", "nameplate1")
assert(ogre.executeTint.vertexColor[4] == 0, "and hides it above the line")
units.nameplate1.health = 80
set("executeColor", false)
assert(ogre.executeTint.hidden, "tint off")
set("executePercent", 0)
assert(ogre.executeLine.hidden, "execute off")

-- Health text and prediction (PLT-08) ---------------------------------------------------------------------------

set("healthFormat", "percent")
assert(not ogre.valueText.hidden and ogre.valueText.text == "80%", "health text: " .. tostring(ogre.valueText.text))
units.nameplate1.health = 60
fire("UNIT_HEALTH", "nameplate1")
assert(ogre.valueText.text == "60%")
set("healthFormat", "none")
assert(ogre.valueText.hidden)
assert(ogre.prediction ~= nil, "the engine's prediction overlays")
set("showPrediction", false)
assert(ogre.prediction.incoming.hidden)
set("showPrediction", true)

-- Cast bars (PLT-06) ---------------------------------------------------------------------------------------------

assert(ogre.cast and engine.CastBar:IsEnabled(ogre.cast) and ogre.cast.unit == "nameplate1", "AuroUI's cast bar")
assert(ogre.cast.points[1][1] == "TOPLEFT" and ogre.cast.points[1][2] == ogre, "under the plate")
set("castStyle", "blizzard")
assert(not engine.CastBar:IsEnabled(ogre.cast) and alpha("nameplate1", "CastBarsContainer") == 1, "Blizzard's cast bar")
set("castStyle", "auro")
set("showCast", false)
assert(not engine.CastBar:IsEnabled(ogre.cast) and alpha("nameplate1", "CastBarsContainer") == 0, "no cast bars at all")
set("showCast", true)
set("castHeight", 20)
assert(ogre.cast.height == 20, "cast bar height")
assert(not ogre.cast.target.hidden, "the cast target name is on by default")
set("castTarget", false)
assert(ogre.cast.target.hidden, "the cast target name off")
set("castTarget", true)
noWrites("indicators")

-- Auras (PLT-07): Blizzard's by default, or AuroUI's row ------------------------------------------------------

-- The client creating a button in a container's group.
local function spawn(container, key)
    local button = client.widget("Button")
    button.registered = {}
    function button:SetIcon(region) self.registered.icon = region end
    function button:SetApplicationCount(region) self.registered.count = region end
    function button:SetDurationText(region) self.registered.time = region end
    function button:SetDurationCooldown(cooldown) self.registered.sweep = cooldown end
    function button:AddDispelTypeTexture(texture, info)
        self.dispel = self.dispel or {}
        self.dispel[#self.dispel + 1] = { texture, info }
    end
    function button:AddPandemicRegion(region)
        self.pandemic = self.pandemic or {}
        self.pandemic[#self.pandemic + 1] = region
    end
    container.groups[key].opts.initializeFrame(button)
    return button
end
local function list(token, key) return part(token, "AurasFrame")[key] end

assert(plates.db.auraStyle == "blizzard" and #state.containers == 0 and not ogre.auraRow, "Blizzard's auras by default")
for _, key in ipairs(AURA_LISTS) do assert(list("nameplate1", key):GetAlpha() == 1, key .. " Blizzard's") end
assert(setting("Highlight priority auras").disabled(), "the row's settings wait for the AuroUI display")
set("auraStyle", "auro")
assert(not setting("Highlight priority auras").disabled())
local row = ogre.auraSet
assert(row and row.auraUnit == "nameplate1" and not row.hidden and not ogre.auraRow.hidden, "AuroUI's row")
assert(row.groups.dispel.filter == "HARMFUL|RAID|INCLUDE_NAME_PLATE_ONLY" and row.groups.dispel.opts.maxFrameCount == 4,
    "dispellable debuffs first")
assert(row.groups.steal.filter == "HELPFUL|RAID_PLAYER_DISPELLABLE" and row.groups.steal.opts.maxFrameCount == 2,
    "then buffs you can purge or steal")
assert(row.groups.debuffs.filter == "HARMFUL|INCLUDE_NAME_PLATE_ONLY|PLAYER|!RAID", "then your other debuffs")
assert(ogre.auraRow.points[1][1] == "BOTTOM" and ogre.auraRow.points[1][2] == ogre.nameText, "above the name")
assert(row.flowAnchor == "BOTTOMLEFT" and row.growth[1] == "right" and row.growth[2] == "up"
    and close(row.lineSize, ogre.width) and row.layouts.debuffs.elementWidth == 18, "laid out along the plate")
assert(list("nameplate1", "DebuffListFrame"):GetAlpha() == 0 and list("nameplate1", "BuffListFrame"):GetAlpha() == 0,
    "Blizzard's buffs and debuffs give way")
assert(list("nameplate1", "CrowdControlListFrame"):GetAlpha() == 1 and list("nameplate1", "LossOfControlFrame"):GetAlpha() == 1
    and alpha("nameplate1", "AurasFrame") == 1, "crowd control and loss of control stay")
-- The priority highlight: the accent border; other debuffs their type.
local accent = engine.Skin:GetColors("AuroPlates").accent
local priority = spawn(row, "dispel")
local edge = priority.auro.edges[1].colorTexture
assert(edge[1] == accent[1] and edge[2] == accent[2] and edge[3] == accent[3], "priority auras in the accent")
assert(not priority.dispel and priority.registered.icon and priority.registered.sweep, "drawn by the client")
local debuff = spawn(row, "debuffs")
assert(debuff.dispel and #debuff.dispel == 4, "other debuffs show their type")
assert(debuff.pandemic and #debuff.pandemic == 4 and not priority.pandemic, "your debuffs get the refresh highlight")
assert(#state.errors == 0, state.errors[1])
-- Settings: a new set of groups gets its own container; the old one hides.
set("auraPriority", false)
local plain = ogre.auraSet
assert(plain ~= row and row.hidden and not plain.hidden, "a container per set of groups")
assert(plain.groups.debuffs.filter == "HARMFUL|INCLUDE_NAME_PLATE_ONLY|PLAYER" and plain.groups.buffs
    and not plain.groups.dispel, "no priority groups")
set("auraOnlyMine", false)
assert(ogre.auraSet.groups.debuffs.filter == "HARMFUL|INCLUDE_NAME_PLATE_ONLY", "everyone's debuffs")
assert(not spawn(ogre.auraSet, "debuffs").pandemic, "no refresh highlight on everyone's debuffs")
set("auraOnlyMine", true)
assert(ogre.auraSet == plain, "containers are reused")
set("auraSize", 24)
assert(debuff.width == 24 and plain.layouts.debuffs.elementWidth == 24, "icon size")
set("auraSize", 18)
set("auraPriority", true)
assert(ogre.auraSet == row and not row.hidden and plain.hidden)
-- Name-only plates hide the row and keep Blizzard's.
set("friendlyNameOnly", true)
assert(priest.nameOnly and priest.auraRow.hidden and list("nameplate2", "DebuffListFrame"):GetAlpha() == 1,
    "name-only plates keep Blizzard's auras")
set("friendlyNameOnly", false)
assert(not priest.auraRow.hidden and list("nameplate2", "DebuffListFrame"):GetAlpha() == 0)
-- A client refusing "!RAID" gets the groups without it.
state.refuseFilter = "!RAID"
set("auraDebuffs", 3)
assert(ogre.auraSet.groups.debuffs.filter == "HARMFUL|INCLUDE_NAME_PLATE_ONLY|PLAYER", "the plain fallback")
state.refuseFilter = "HARMFUL"
set("auraDebuffs", 5)
assert(not ogre.auraSet and ogre.auraRow.hidden and list("nameplate1", "DebuffListFrame"):GetAlpha() == 1,
    "a refused row keeps Blizzard's auras")
state.refuseFilter = nil
set("auraDebuffs", 4)
assert(ogre.auraSet == row)
-- Back to Blizzard's.
set("auraStyle", "blizzard")
assert(not ogre.auraSet and ogre.auraRow.hidden and row.hidden, "AuroUI's row hidden")
for _, key in ipairs(AURA_LISTS) do assert(list("nameplate1", key):GetAlpha() == 1, key .. " given back") end
set("auraStyle", "auro")
assert(ogre.auraSet == row and list("nameplate1", "BuffListFrame"):GetAlpha() == 0)
noWrites("auras")

-- Units come and go; unit frames are pooled (PLT-12) ---------------------------------------------------------------

state.alias.mouseover = "nameplate1"
fire("UPDATE_MOUSEOVER_UNIT")
assert(plates.mouseover == ogre)
fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
assert(plates.mouseover == nil and ogre.hover.hidden, "a removed plate drops its highlight")
state.alias.mouseover = nil
assert(overlay("nameplate1") == nil and ogre.hidden and not ogre.active, "removed")
assert(alpha("nameplate1", "HealthBarsContainer") == 1 and alpha("nameplate1", "name") == 0.7,
    "Blizzard's parts are given back as they were")
assert(not engine.CastBar:IsEnabled(ogre.cast), "its cast bar stops")
-- Blizzard hands the same unit frame to a skipped plate: it is never left faded.
local pooled = state.plates.nameplate1.UnitFrame
state.plates.nameplate1 = nil
units.nameplate7 = { name = "Ore Vein", friend = true, level = 1, health = 100, reaction = 4, guid = "Object-7" }
state.widgetsOnly.nameplate7 = true
plate("nameplate7", pooled)
fire("NAME_PLATE_UNIT_ADDED", "nameplate7")
assert(alpha("nameplate7", "HealthBarsContainer") == 1, "a widget-only plate keeps Blizzard's parts")
fire("NAME_PLATE_UNIT_REMOVED", "nameplate7")
state.widgetsOnly.nameplate7 = nil
units.nameplate7.attack, units.nameplate7.friend, units.nameplate7.reaction = true, false, 2
fire("NAME_PLATE_UNIT_ADDED", "nameplate7")
assert(overlay("nameplate7").active and alpha("nameplate7", "HealthBarsContainer") == 0, "the pooled frame faded again")
-- Blizzard may hand the frame on before the old unit's removal arrives.
units.nameplate9 = { name = "Kobold", attack = true, friend = false, level = 60, health = 100, reaction = 2,
    guid = "Creature-9", combat = true, threat = { false, 0 } }
plate("nameplate9", pooled)
fire("NAME_PLATE_UNIT_ADDED", "nameplate9")
assert(overlay("nameplate7") == nil and overlay("nameplate9").active, "one overlay per unit frame")
fire("NAME_PLATE_UNIT_REMOVED", "nameplate7")
assert(alpha("nameplate9", "HealthBarsContainer") == 0, "the late removal leaves the new plate faded")
fire("NAME_PLATE_UNIT_REMOVED", "nameplate9")
assert(alpha("nameplate9", "HealthBarsContainer") == 1 and alpha("nameplate9", "name") == 0.7, "and given back once")
state.plates.nameplate7, state.plates.nameplate9 = nil, nil
-- The same base serving a new unit token before the old one's removal.
local priestBase = state.plates.nameplate2
local priestFrame = priestBase.UnitFrame
units.nameplate10 = units.nameplate2
state.plates.nameplate10 = priestBase
rawset(priestBase, "UnitFrame", unitFrame("UnitFrame:nameplate10"))
priestBase.UnitFrame.parent = priestBase
fire("NAME_PLATE_UNIT_ADDED", "nameplate10")
assert(overlay("nameplate2") == nil and overlay("nameplate10") == priest, "one unit per base")
assert(priestFrame.HealthBarsContainer:GetAlpha() == 1, "the old unit frame is given back")
fire("NAME_PLATE_UNIT_REMOVED", "nameplate2")
assert(overlay("nameplate10") == priest and priest.active, "the old token's late removal leaves the new one")
fire("NAME_PLATE_UNIT_REMOVED", "nameplate10")
rawset(priestBase, "UnitFrame", priestFrame)
state.plates.nameplate10, units.nameplate10 = nil, nil
fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
plate("nameplate1", pooled)
fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
ogre = overlay("nameplate1")
-- Soft-interact: targeting the mailbox gives it an overlay.
state.alias.target = "nameplate5"
fire("PLAYER_SOFT_INTERACT_CHANGED")
assert(overlay("nameplate5") and overlay("nameplate5").active, "a targeted soft-interact object")
state.alias.target = nil
fire("PLAYER_SOFT_INTERACT_CHANGED")
assert(not overlay("nameplate5").active and alpha("nameplate5", "HealthBarsContainer") == 1, "and back")
-- A target change alone decides it too.
state.alias.target = "nameplate5"
fire("PLAYER_TARGET_CHANGED")
assert(overlay("nameplate5").active and alpha("nameplate5", "HealthBarsContainer") == 0, "targeted without a soft event")
state.alias.target = nil
fire("PLAYER_TARGET_CHANGED")
assert(not overlay("nameplate5").active and alpha("nameplate5", "HealthBarsContainer") == 1, "untargeted")
-- A plate whose unit frame arrives after the event: one retry on the next frame.
units.nameplate11 = { name = "Late Imp", attack = true, friend = false, level = 60, health = 100, reaction = 2,
    guid = "Creature-11", combat = true, threat = { false, 0 } }
local late = plate("nameplate11")
local lateFrame = late.UnitFrame
rawset(late, "UnitFrame", nil)
state.timers = {}
for _, frame in ipairs(created) do
    if frame.events.NAME_PLATE_UNIT_ADDED and frame.scripts.OnEvent then
        frame.scripts.OnEvent(frame, "NAME_PLATE_UNIT_ADDED", "nameplate11")
    end
end
assert(not overlay("nameplate11").active, "no unit frame yet")
rawset(late, "UnitFrame", lateFrame)
runTimers()
assert(overlay("nameplate11").active and alpha("nameplate11", "HealthBarsContainer") == 0, "attached on the retry")
fire("NAME_PLATE_UNIT_REMOVED", "nameplate11")
state.plates.nameplate11 = nil
-- A loading screen redraws everything.
fire("PLAYER_ENTERING_WORLD")
assert(overlay("nameplate1").active and overlay("nameplate2").active)
noWrites("pooling")

-- Blizzard's nameplate settings (PLT-11) ---------------------------------------------------------------------------

local enemies = setting("Show enemy plates")
assert(enemies.get() == true)
enemies.set(false)
assert(state.cvars.nameplateShowEnemies == "0", "written to Blizzard's setting")
assert(setting("Shrink distant plates").get() == true, "0.8 shrinks")
setting("Shrink distant plates").set(false)
assert(state.cvars.nameplateMinScale == "1")
assert(setting("Stacked plate spacing").get() == 1.1)
assert(setting("Stack enemy plates").hidden() and setting("Show friendly player plates").hidden(),
    "settings this client lacks are hidden")
-- Forever's names: friendly players and NPCs apart, stacking as two bits of one setting.
for name, label in pairs({ nameplateShowFriendlyPlayers = "Show friendly player plates",
    nameplateShowFriendlyNpcs = "Show friendly NPC plates",
    nameplateShowFriendlyPlayerMinions = "Show friendly minions" }) do
    state.cvars[name] = "0"
    local entry = setting(label)
    assert(not entry.hidden() and entry.get() == false, label)
    entry.set(true)
    assert(state.cvars[name] == "1" and entry.get(), label)
end
state.bitfield["nameplateStackingTypes:1"], state.bitfield["nameplateStackingTypes:2"] = true, false
local stackEnemy, stackFriendly = setting("Stack enemy plates"), setting("Stack friendly plates")
assert(not stackEnemy.hidden() and stackEnemy.get() and not stackFriendly.get())
stackFriendly.set(true)
stackEnemy.set(false)
assert(state.bitfield["nameplateStackingTypes:1"] == false and state.bitfield["nameplateStackingTypes:2"] == true,
    "each kind stacks on its own")
assert(setting("Blizzard's aggro flare").get() == true)
setting("Blizzard's aggro flare").set(false)
assert(state.bitfield["nameplateThreatDisplay:1"] == false, "the flare is a bit of the threat display setting")
-- PLT-13: Keep plates on screen is Blizzard's off-screen option.
assert(setting("Keep plates on screen").hidden(), "hidden when the client lacks it")
state.cvars.nameplateShowOffscreen = "0"
local onScreen = setting("Keep plates on screen")
assert(not onScreen.hidden() and onScreen.get() == false)
onScreen.set(true)
assert(state.cvars.nameplateShowOffscreen == "1" and onScreen.get())
onScreen.set(false)
assert(state.cvars.nameplateShowOffscreen == "0")
state.combat = true
assert(enemies.disabled(), "Blizzard locks them in combat")
enemies.set(true)
assert(state.cvars.nameplateShowEnemies == "0" and hasOutput("locks nameplate settings"), "nothing written in combat")
state.combat = false

-- Commands -------------------------------------------------------------------------------------------------------

command("role tank")
assert(plates.db.threatRole == "tank" and hasOutput("threat role: tank"))
command("role")
assert(plates.db.threatRole == "damage", "no argument cycles")
command("role healer")
assert(plates.db.threatRole == "damage")
command("role auto")
assert(plates.db.threatRole == "auto" and hasOutput("threat role: automatic (damage)"))
command("refresh")
assert(hasOutput("refreshed 3 plates"), state.output[#state.output])
command("nonsense")
assert(hasOutput("use /auro plates"))

-- Chosen mobs (PLT-14): their own color and size, by NPC ID ------------------------------------------------------

local ogreNow = overlay("nameplate1")
units.nameplate1.guid = "Creature-0-1-0-1-3000-00000A"
command("unit color red")
assert(hasOutput("target a mob first"), "needs a target")
state.alias.target = "nameplate2"
command("unit color red")
assert(hasOutput("target a mob first"), "players can't be chosen")
state.alias.target = "nameplate1"
command("unit color red")
assert(plates.db.units[3000] and plates.db.units[3000].name == "Ogre Brute", "kept by NPC ID")
r, g, b = unpack(barColor("nameplate1"))
assert(r == 0.9 and g == 0.15 and b == 0.15 and ogreNow.colorState == "unit", "its own color")
command("unit color mauve")
assert(hasOutput("use /auro plates unit color"), "known colors only")
local before = ogreNow.width
command("unit size 1.5")
assert(plates.db.units[3000].scale == 1.5 and close(ogreNow.width, before * 1.5), "its own size")
command("unit size 9")
assert(hasOutput("use /auro plates unit size"), "within limits")
-- Another copy of the same mob matches; a hidden GUID never does.
units.nameplate6.guid = "Creature-0-1-0-2-3000-00000B"
plates:RefreshAll()
r, g, b = unpack(barColor("nameplate6"))
assert(r == 0.9 and g == 0.15, "every copy")
units.nameplate6.guid = secret
plates:RefreshAll()
assert(overlay("nameplate6").colorState ~= "unit", "a hidden GUID keeps the usual color")
units.nameplate6.guid = "Creature-6"
-- Tapped by others still shows grey.
units.nameplate1.tapped = true
plates:RefreshAll()
assert(ogreNow.colorState == "tapped", "tapped comes first")
units.nameplate1.tapped = nil
state.output = {}
command("unit list")
assert(hasOutput("Ogre Brute (3000)") and hasOutput("size 1.50"), "the list")
command("unit clear")
assert(not plates.db.units[3000] and close(ogreNow.width, before) and ogreNow.colorState ~= "unit", "cleared")
command("unit list")
assert(hasOutput("no mobs have their own"))
state.alias.target = nil
units.nameplate1.guid = "Creature-1"
plates:RefreshAll()

-- Repair and profiles --------------------------------------------------------------------------------------------

local damaged = { width = 900, castStyle = "native", threatRole = "healer", threatColors = { secure = "green" },
    showTarget = "yes", nonTargetAlpha = 0, units = { [5] = { name = "A", scale = 9 }, [6] = { name = "B", scale = 1.2,
    color = "red" }, x = {} } }
local fixed = plates:Repair(damaged)
assert(#fixed >= 6 and damaged.width == 110 and damaged.castStyle == "auro" and damaged.threatRole == "auto"
    and damaged.showTarget == true and damaged.nonTargetAlpha == 1 and damaged.threatColors.secure[2] == 0.80,
    table.concat(fixed, ","))
assert(damaged.threatColors.aggro[1] == 1, "missing colors filled in")
assert(not damaged.units[5] and damaged.units[6].scale == 1.2 and not damaged.units[6].color and not damaged.units.x,
    "chosen mobs cleaned")
set("width", 130)
assert(engine:CreateProfile("Second"))
runTimers()
assert(not plates.active and next(plates.byUnit) == nil and alpha("nameplate1", "HealthBarsContainer") == 1,
    "a new profile has AuroPlates off, Blizzard's plates back")
assert(engine:SetModuleEnabled("AuroPlates", true))
runTimers()
assert(plates.db.width == 110 and close(overlay("nameplate1").width, 110 + (engine.Theme:EdgesOn() and engine.Theme.PLATE_EXTRA_WIDTH or 0)), "the new profile's defaults")
assert(engine:SetProfile("Default"))
runTimers()
assert(plates.active and close(overlay("nameplate1").width, 130), "switching back restyles live")

-- Combat, then off ---------------------------------------------------------------------------------------------------

state.combat = true
fire("PLAYER_REGEN_DISABLED")
units.nameplate8 = { name = "Imp", attack = true, friend = false, level = 60, health = 100, reaction = 2,
    guid = "Creature-8", combat = true, threat = { false, 0 } }
plate("nameplate8")
fire("NAME_PLATE_UNIT_ADDED", "nameplate8")
assert(overlay("nameplate8").active and overlay("nameplate8").cast, "plates arrive in combat too")
local ok, when = engine:SetModuleEnabled("AuroPlates", false)
assert(ok and when == "combat", "turning off waits for combat")
assert(plates.active)
state.combat = false
fire("PLAYER_REGEN_ENABLED")
runTimers()
assert(not plates.active and next(plates.byUnit) == nil, "off")
for token in pairs(state.plates) do
    for _, key in ipairs(PARTS) do
        assert(alpha(token, key) == (token == "nameplate1" and key == "name" and 0.7 or 1),
            token .. "." .. key .. " given back")
    end
    for _, key in ipairs(AURA_LISTS) do
        assert(list(token, key):GetAlpha() == 1, token .. "." .. key .. " given back")
    end
end
for _, frame in pairs(plates.overlays) do
    assert(not frame.auraSet and (not frame.auraRow or frame.auraRow.hidden), "every aura row hidden")
end
for _, frame in pairs(plates.overlays) do assert(frame.hidden and not frame.active, "every overlay hidden") end
assert(next(plates.recorded) == nil, "nothing left recorded")
fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(next(plates.byUnit) == nil, "silent while off")
noWrites("off")
assert(#state.errors == 0, state.errors[1])
print("AuroPlates: overlays, Blizzard's parts, colors and threat, target, name-only, level, execute, casts, auras, "
    .. "pooling, settings, commands, repair and turning off passed")

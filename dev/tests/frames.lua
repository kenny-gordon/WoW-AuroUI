-- M5a and M5b: AuroFrames' solo frames on the engine unit frame builder: formats and
-- the custom text, colors, names, status, restricted values, frame types
-- through the Cleaner, vehicle, tooltips, the fader, anchored positions that
-- follow the action stack, settings, combat deferral, reload, profiles,
-- repair of damaged settings; portraits and
-- combat feedback, the detail row, status icons, highlights and prediction.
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
    hotkey:SetFontObject("NumberFontNormalSmallGray") -- Blizzard's hotkey text has one.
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
    for _, file in ipairs({ "Frame", "Cast", "PlayerAuras", "ClassResources", "Groups", "Bosses", "FlagCarriers", "RaidTools", "Fader", "Core" }) do
        load("AuroFrames/" .. file .. ".lua", "AuroFrames", f)
    end
    if withBars then
        local bars = {}
        for _, file in ipairs({ "Bars", "Buttons", "Hotkeys", "Status", "Menus", "LootRolls", "Durability", "Fade", "Core" }) do load("AuroBars/" .. file .. ".lua", "AuroBars", bars) end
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
-- The overview's tick box turns it on; the module's own quick action is Move.
local controls = engine.modules.AuroFrames.options.controls
assert(#controls == 1 and controls[1].label() == "Move")
env.SlashCmdList.AUROENGINE("")
local options = env.AuroEngineOptions
assert(options.rows[1].name.text == "Unit Frames" and not options.rows[1].switch.mark:IsShown())
options.rows[1].switch:Click()
assert(engine:IsModuleEnabled("AuroFrames") and options.rows[1].switch.mark:IsShown())
-- Its page carries the quick action.
options.rows[1].open:Click()
assert(options.page.controls[1]:IsShown() and options.page.controls[1]:GetText() == "Move")
engine:SelectOptionsPage(nil)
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
assert(player.width == 260 and player.height == 60 and target.width == 260 and target.height == 60)
assert(focus.width == 135 and focus.height == 44 and pet.width == 115 and tot.height == 37)
for name in pairs(blizzard) do assert(env[name]:GetParent() == hidden, name .. " parked") end
assert(env.TargetFrameToT:GetParent() == hidden and env.FocusFrameToT:GetParent() == hidden)

-- Positions keep their screen edge (Aurochs): player and target beside the
-- action bars, measured from the screen bottom, so the stack's height leaves
-- them be; the pet and target of target above them on their outer edges.
local function point(frame) return frame.points[1] end
assert(point(player)[1] == "BOTTOMRIGHT" and point(player)[2] == env.UIParent and point(player)[3] == "BOTTOM")
assert(point(player)[4] == -280 and point(player)[5] == 81)
assert(point(target)[1] == "BOTTOMLEFT" and point(target)[4] == 280 and point(target)[5] == 81)
assert(point(pet)[1] == "BOTTOMLEFT" and point(pet)[4] == -540 and point(pet)[5] == 196)
assert(point(tot)[1] == "BOTTOMRIGHT" and point(tot)[4] == 395 and point(focusTarget)[4] == 280)
engine.Layout:SetBottomStack("Test", 200)
assert(point(player)[5] == 81 and point(target)[5] == 81, "beside the stack, not on it")
engine.Layout:SetBottomStack("Test", nil)

-- Blizzard Classic and Modern: the unit frames take Blizzard's spots at the
-- size of Blizzard's visible frame (portrait and bars), drawn flat; no frame
-- covers another at 1920x1080. Aurochs brings back its own.
local function rect(position, width, height)
    local function across(spot) return spot:find("LEFT") and 0 or spot:find("RIGHT") and 1 or 0.5 end
    local function up(spot) return spot:find("BOTTOM") and 0 or spot:find("TOP") and 1 or 0.5 end
    local relative = position.relPoint or position.point
    local left = across(relative) * 1920 + position.x - across(position.point) * width
    local bottom = up(relative) * 1080 + position.y - up(position.point) * height
    return { left, bottom, left + width, bottom + height }
end
local function apart(a, b) return a[3] <= b[1] or b[3] <= a[1] or a[4] <= b[2] or b[4] <= a[2] end
local unitFrames = { player = player, target = target, focus = focus, pet = pet, targettarget = tot,
    focustarget = focusTarget }

-- Aurochs, everything a frame draws at its defaults: the iron edge (3 round
-- it), the aura rows under it (and the focus's detail row), a cast bar above
-- the target and focus, and the bull's head right of an elite's portrait.
do
    local EDGE, drawn = 3, {}
    for unit, frame in pairs(unitFrames) do
        local cfg = frames.db.units[unit]
        local box = rect(frames.db.positions[unit], frame.width, frame.height)
        local columns = math.floor((cfg.width + 1) / (cfg.auraSize + 1))
        local rows = math.ceil((cfg.buffCount + cfg.debuffCount) / columns)
        local head = 0
        if unit == "target" or unit == "focus" then
            local art = engine.Theme.HORNS.gold
            head = (art.width - art.right) * select(2, engine.Theme:HornPieces("gold", frame.height))
        end
        drawn[unit] = { box[1] - EDGE, box[2] - EDGE - 1 - rows * (cfg.auraSize + 1) - (unit == "focus" and 13 or 0),
            box[3] + math.max(EDGE, head), box[4] + (head > 0 and 2 + frames.db.castHeight or 0) + EDGE }
    end
    for one, a in pairs(drawn) do
        for other, b in pairs(drawn) do assert(one == other or apart(a, b), "aurochs: " .. one .. " on " .. other) end
    end
end

for _, name in ipairs({ "classic", "modern" }) do
    assert(engine.Layout:ApplyLayout(name))
    local positions = frames.db.positions
    local boxes = {}
    for unit, frame in pairs(unitFrames) do
        local position = positions[unit]
        assert(point(frame)[1] == position.point and point(frame)[4] == position.x and point(frame)[5] == position.y, unit)
        boxes[unit] = rect(position, frame.width, frame.height)
    end
    for one, a in pairs(boxes) do
        for other, b in pairs(boxes) do assert(one == other or apart(a, b), name .. ": " .. one .. " on " .. other) end
    end
end
-- Blizzard's spots, moved in by the clear margin round Blizzard's art.
assert(engine.Layout:ApplyLayout("classic"))
assert(point(player)[1] == "TOPLEFT" and point(player)[3] == "TOPLEFT" and point(player)[4] == 4 + 24 and point(player)[5] == -4 - 19)
assert(point(target)[4] == 250 + 17 and point(tot)[4] == 374 + 5 and point(focus)[4] == 500 + 17 and point(focus)[5] == -240 - 19)
assert(engine.Layout:ApplyLayout("modern"))
assert(point(player)[1] == "BOTTOMRIGHT" and point(player)[3] == "BOTTOM" and point(player)[4] == -300 - 21 and point(player)[5] == 250 + 21)
assert(point(target)[1] == "BOTTOMLEFT" and point(target)[4] == 300 + 17 and point(focus)[4] == 520 + 17)
assert(point(tot)[4] == 424 + 5 and point(tot)[5] == 183 + 7)

-- AuroUI's flat look in Blizzard's layouts: no Blizzard art, the flat bar
-- backgrounds, AuroUI's text; secure clicks stay.
local function shown(region) return region:IsShown() end
assert(player.width == 187 and player.height == 60 and target.width == 189 and focus.width == 189)
assert(pet.width == 115 and pet.height == 37 and tot.width == 115 and focusTarget.height == 37)
assert(player.auro.art == nil and player.artHolder == nil, "no Blizzard frame art")
assert(shown(player.health.bg) and shown(player.power.bg))
assert(player.health.barTexture ~= "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Health")
assert(player.nameText.font[2] == 11)
assert(player.attributes["*type1"] == "target" and player.attributes["*type2"] == "togglemenu")
assert(target.castBar, "the target keeps its cast bar")
-- Only the size waits for Aurochs; the player's own values stay saved.
local function settingFor(key)
    for _, setting in ipairs(engine.modules.AuroFrames.options.settings) do
        if setting.key == key then return setting end
    end
end
local widthSetting = settingFor("units.player.width")
assert(widthSetting.disabled() == true and widthSetting.disabledReason():find("Aurochs"))
assert(profile().units.player.width == 260)
assert(settingFor("units.player.healthFormat").disabled == nil, "text formats stay the player's")
assert(engine.Layout:ApplyLayout("aurochs"))
assert(point(player)[4] == -280 and point(player)[5] == 81 and point(target)[4] == 280 and point(pet)[4] == -540)
-- Aurochs restores the player's sizes.
assert(not widthSetting.disabled())
assert(player.width == 260 and player.height == 60 and focus.width == 135 and pet.width == 115 and tot.height == 37)
assert(player.power.points[1][1] == "BOTTOMLEFT" and player.power.height == 10)
-- Text: Blizzard's font with its soft shadow, no outline (the user's M5 choice).
assert(player.nameText.font[1] == env.STANDARD_TEXT_FONT and player.nameText.font[2] == 11
    and player.nameText.font[3] == "")
assert(player.nameText.shadowOffset[1] == 1 and pet.nameText.font[2] == 10)
assert(engine.Appearance:Set(nil, "outline", "thick"))
assert(player.nameText.font[3] == "", "the fixed style ignores the Appearance outline")
assert(engine.Appearance:Set(nil, "outline", "auto"))
-- The Aurochs theme puts horn frames on the main frames, the bull's head on
-- the outer side (the player's left, the target's and focus's right).
local Theme = engine.Theme
assert(Theme:GetHorns(player) == nil or not Theme:GetHorns(player):IsShown(), "none in Flat")
assert(engine.Appearance:Set(nil, "theme", "aurochs"))
assert(not (Theme:GetHorns(player) and Theme:GetHorns(player):IsShown()), "the player frame: off by default")
assert(not (Theme:GetHorns(target) and Theme:GetHorns(target):IsShown()), "an ordinary target: none")
-- Portraits without horns get a thin border in the unit's metal instead.
local function border(frame)
    local texture = Theme:GetBorder(frame)
    return texture and not texture.hidden and texture.texture:match("Border(%a+)$") or nil
end
assert(border(player) == "Iron" and border(target) == "Iron", "ordinary units: iron borders")
assert(engine.Appearance:Set(nil, "portraitBorders", false) and not border(player) and not border(target))
assert(engine.Appearance:Set(nil, "portraitBorders", true) and border(player) == "Iron")
-- Every frame without horns gets an iron edge: crisp lines, iron then black.
local function edged(frame) local edge = Theme:GetEdge(frame); return edge ~= nil and edge:IsShown() end
assert(edged(player) and edged(target) and #Theme:GetEdge(player).pieces == 8)
do
    local edge = Theme:GetEdge(player)
    assert(edge.width == 2 and edge.iron[1].colorTexture and edge.iron[1].colorTexture[1] == Theme.IRON_LIGHT[1], "lit top")
    assert(edge.iron[2].colorTexture[1] == Theme.IRON_DARK[1] and edge.line[1].colorTexture[1] == 0, "shaded bottom, black line")
    Theme:SetEdgeColor(player, 1, 0.82, 0)
    assert(edge.iron[2].colorTexture[2] == 0.82, "a tint paints every side")
    Theme:SetEdgeColor(player)
    assert(edge.iron[2].colorTexture[1] == Theme.IRON_DARK[1], "and gives the iron back")
end
assert(engine.Appearance:Set(nil, "ironEdges", false) and not edged(player))
assert(engine.Appearance:Set(nil, "ironEdges", true) and edged(player))
local classify = env.UnitClassification
env.UnitClassification = function(unit) return unit == "target" and "rareelite" or "normal" end
UnitFrame:Update(target)
assert(Theme:GetHorns(target):IsShown() and Theme:GetHorns(target).color == "mixed", "follows the target's kind")
assert(Theme:GetHorns(target).side == "RIGHT")
assert(not border(target), "horns frame it: no border")
assert(not edged(target), "nor an iron edge")
assert(engine.Appearance:Set(nil, "hornPlayer", true))
assert(Theme:GetHorns(player):IsShown() and Theme:GetHorns(player).side == "LEFT" and Theme:GetHorns(player).color == "iron")
assert(Theme:GetHorns(env.AuroFramesPet) == nil, "small frames stay plain")
env.UnitClassification = classify
UnitFrame:Update(target)
assert(not Theme:GetHorns(target):IsShown())
assert(engine.Appearance:Set(nil, "hornPlayer", false))
assert(engine.Appearance:Set(nil, "hornPlayer", true))
assert(engine.Appearance:Set(nil, "theme", "flat") and not Theme:GetHorns(player):IsShown())
assert(not border(player) and not border(target), "no borders in Flat")
assert(not edged(player) and not edged(target), "no edges in Flat")

-- Health text formats. "Missing" shows nothing at full health.
assert(player.health.value == 40 and player.health.maximum == 100)
assert(player.valueText.text == "40 / 100" and player.nameText.text == "player", "health numbers by default")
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
set("units.target.healthFormat", "missing")
state.health.target = secret
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.health.value == secret and target.valueText.text == "secret:-%d")
state.curveFraction = 1
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.valueText.textColor[4] == 0, "full restricted health fades")
-- Another format at full health: the numbers are opaque again.
set("units.target.healthFormat", "currentMax")
assert(target.valueText.textColor[4] == 1, "the numbers stayed invisible after the fade")
set("units.target.healthFormat", "missing")
assert(target.valueText.textColor[4] == 0)
-- A font or appearance change must not make faded text opaque.
engine.Media:Apply()
assert(target.valueText.textColor[4] ~= 1, "restyling undid the client's fade")
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
state.curveFraction = 0.5
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.valueText.textColor[4] == 1)
-- The client cannot measure restricted text, so a long name beside it still
-- shrinks to fit room kept for a short value, instead of being cut.
local stringWidth = client.methods.GetStringWidth
client.methods.GetStringWidth = function(self)
    if type(self.text) == "string" and self.text:find("^secret:") then return secret end
    return stringWidth(self)
end
state.names.target = string.rep("W", 60)
target.scripts.OnEvent(target, "UNIT_NAME_UPDATE", "target")
assert(target.auro.nameSize and target.auro.nameSize < target.auro.textSize, "the long name kept its size")
-- Two lines (the solo frames' default): the name has the top line to itself
-- and the value sits under it on the right, so a name that only fails to fit
-- beside the value keeps its size.
assert(target.auro.twoLines and target.auro.linePad >= 1)
assert(target.nameText.points[1][1] == "TOPLEFT" and target.nameText.points[2][1] == "TOPRIGHT")
assert(target.valueText.points[1][1] == "BOTTOMRIGHT" and target.valueText.points[1][2] == target.health)
state.names.target = string.rep("W", 28)
target.scripts.OnEvent(target, "UNIT_NAME_UPDATE", "target")
assert(target.auro.nameSize == target.auro.textSize, "two lines: the name keeps its size")
set("units.target.twoLineText", false)
target.scripts.OnEvent(target, "UNIT_NAME_UPDATE", "target")
assert(not target.auro.twoLines and target.auro.nameSize < target.auro.textSize, "one line: it shrinks")
assert(target.nameText.points[2][3] == "LEFT" and target.nameText.points[2][2] == target.valueText)
set("units.target.twoLineText", true)
set("units.target.height", 30)
assert(not target.auro.twoLines, "a short health bar keeps one line")
set("units.target.height", 60)
assert(target.auro.twoLines)
state.names.target = nil
client.methods.GetStringWidth = stringWidth
target.scripts.OnEvent(target, "UNIT_NAME_UPDATE", "target")
assert(format("currentMax", "target") == "secret:%d / %d")
assert(format("custom", "target") == "secret:%d / %d")
state.health.target = nil
assert(format("missing", "target") == "-60" and target.valueText.textColor[4] == 1,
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
-- ENG-90: the player's own reaction and power colors, Blizzard's again when off.
set("customColors", true)
assert(target.health.barColor[1] == 0.8, "the hostile default is Blizzard's")
set("unitColors.hostile", { 0.3, 0.4, 0.5 })
assert(target.health.barColor[1] == 0.3 and target.health.barColor[3] == 0.5, "the chosen hostile color")
set("unitColors.MANA", { 0.6, 0.1, 0.7 })
assert(player.power.barColor[1] == 0.6 and player.power.barColor[3] == 0.7)
assert(player.health.barColor[1] == 0.1, "class colors stay Blizzard's")
set("customColors", false)
assert(target.health.barColor[1] == 0.9 and player.power.barColor[3] == 1)
profile().unitColors.hostile = "red"
assert(frames:Repair(profile())[1] == "unitColors.hostile" and profile().unitColors.hostile[1] == 0.8, "repaired")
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
-- A long name shrinks toward Smallest text before the client cuts it; a short
-- one gets the full size back.
function target.nameText:GetStringWidth() return #(self.text or "") * self.font[2] / 2 end
local fullSize = target.nameText.font[2]
state.names.target = string.rep("Longname ", 8)
target.scripts.OnEvent(target, "UNIT_NAME_UPDATE", "target")
local fitted = target.nameText.font[2]
assert(fitted < fullSize and fitted == 10, "long names shrink, down to the minimum")
target.scripts.OnEvent(target, "UNIT_NAME_UPDATE", "target")
assert(target.nameText.font[2] == fitted, "a second measure keeps the fitted size")
state.names.target = "Ünïcode Name"
target.scripts.OnEvent(target, "UNIT_NAME_UPDATE", "target")
assert(target.nameText.font[2] == fullSize)
target.nameText.GetStringWidth = nil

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
assert(engine.ClickFrames:IsRegistered(target) and engine.ClickFrames:Count() == 66,
    "six frames, five party cells, forty raid cells, five main tanks, five bosses and five flag carriers")
set("units.target.display", "blizzard")
assert(target.hidden and not target.watched and env.TargetFrame:GetParent() == env.UIParent)
assert(not engine.ClickFrames:IsRegistered(target), "click-casting only binds shown frames")
assert(next(target.events) == nil and next(cast.events) == nil)
assert(env.TargetFrameToT:GetParent() == hidden, "the target of target stays replaced")
set("units.target.display", "both")
assert(not target.hidden and target.watched and env.TargetFrame:GetParent() == env.UIParent)
set("units.target.display", "hidden")
assert(target.hidden and env.TargetFrame:GetParent() == hidden)
set("units.target.display", "auro")
assert(not target.hidden and env.TargetFrame:GetParent() == hidden and cast.events.UNIT_SPELLCAST_START)

-- A frame that cannot draw health gives Blizzard's back until the next change.
-- /auro report's self-test names it.
local function selfTest()
    local results = {}
    for _, module in ipairs(engine:GetModules()) do
        if module.name == "AuroFrames" then
            module.options.selfTest(function(level, message) results[#results + 1] = level .. " " .. message end)
        end
    end
    return table.concat(results, "\n")
end
assert(not selfTest():find("warn") and not selfTest():find("fail") and selfTest():find("pass %d+ unit frame"))
state.failHealth = true
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.health.alpha == 0 and env.TargetFrame:GetParent() == env.UIParent)
assert(selfTest():find("warn the target frame cannot draw health", 1, true), selfTest())
state.failHealth = false
target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
assert(target.health.alpha == 1)
set("units.target.width", 190)
assert(env.TargetFrame:GetParent() == hidden and target.width == 190)

-- Secure changes wait for combat to end.
state.combat = true
set("units.player.width", 220)
assert(profile().units.player.width == 220 and player.width == 260)
set("units.focus.display", "blizzard")
assert(not focus.hidden and env.FocusFrame:GetParent() == hidden)
afterCombat()
assert(player.width == 220 and focus.hidden and env.FocusFrame:GetParent() == env.UIParent)
set("units.focus.display", "auro")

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
set("fader.focus", false)
assert(player.alpha == 0.5 and focus.alpha == 1, "only the player fades")
set("fader.enabled", false)
assert(player.alpha == 1 and focus.alpha == 1)
assert(not engine:SetOption("AuroFrames", "fader.focus", true), "greyed out while nothing fades")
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
assert(point(mover)[1] == "BOTTOMRIGHT" and point(mover)[5] == 81)
mover.scripts.OnDragStart(mover)
mover.centerX, mover.centerY = 300, 250
mover.scripts.OnDragStop(mover)
local positions = profile().positions
assert(positions.player.point == "BOTTOMRIGHT" and not positions.player.stack)
assert(positions.player.x == -90 and positions.player.y == 220, positions.player.x .. " " .. positions.player.y)
assert(point(player)[4] == -90 and point(player)[5] == 220)
assert(engine.Layout:SetOffset(engine.Layout:GetEntry("AuroFrames:player"), "y", 30))
assert(positions.player.y == 30 and point(player)[5] == 30)
local ok, failure = engine.Layout:SetOffset(engine.Layout:GetEntry("AuroFrames:player"), "y", 700)
assert(not ok and failure:find("Enter a number from %-30 to 570"), failure)
env.SlashCmdList.AUROENGINE("frames reset")
assert(positions.player.x == -280 and positions.player.y == 81 and point(player)[5] == 81)
set("units.focus.display", "blizzard")
assert(movers.focus.hidden, "no mover for a Blizzard frame")
set("units.focus.display", "auro")
env.SlashCmdList.AUROENGINE("frames lock")
assert(mover.hidden)
assert(engine.Layout:SetOption("align", true))

-- The page shows one frame at a time; a search shows every frame.
engine:SelectOptionsPage("AuroFrames")
client.row(engine, options.page, "Edit frame")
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
assert(find("Power bar height") and not find("Custom health text"), "only expert settings are advanced")
find("Edit frame").set("target")
assert(find("Frame type", "units.target.display") and not find("Frame type", "units.player.display"))
assert(find("Target frame"))
engine:SelectOptionsPage(nil)

-- M5b: the portrait beside the bars, cropped square; the bars make room.
local edge = engine.Pixel:Px(1, player)
client.methods.SetAtlas = function(self, name) self.atlas, self.texture = name, nil end
client.methods.SetJustifyH = function(self, value) self.justifyH = value end
env.SetPortraitTexture = function(texture, unit)
    if state.failPortrait then error("no portrait") end
    texture.texture = "portrait:" .. unit
end
local function anchor(object, name)
    for _, entry in ipairs(object.points) do
        if entry[1] == name then return entry end
    end
end
player.scripts.OnEvent(player, "UNIT_PORTRAIT_UPDATE", "player")
local face = player.portrait
assert(face.texture == "portrait:player" and face.texCoord[1] == 0.15 and face.texCoord[2] == 0.85)
assert(face.width == player.height - 2 * edge and face.height == face.width and not face.hidden)
assert(anchor(face, "TOPLEFT") and anchor(player.health, "TOPLEFT")[4] == 2 * edge + face.width)
assert(anchor(target.portrait, "TOPRIGHT") and anchor(target.health, "BOTTOMRIGHT")[4] == -(2 * edge + target.portrait.width))
state.failPortrait = true
player.scripts.OnEvent(player, "UNIT_PORTRAIT_UPDATE", "player")
assert(face.texture == nil, "a portrait that cannot be drawn is cleared")
state.failPortrait = nil
player.scripts.OnEvent(player, "UNIT_MODEL_CHANGED", "player")
assert(face.texture == "portrait:player")
-- Blizzard's layouts keep AuroUI's square crop, sized to the frame.
assert(engine.Layout:ApplyLayout("classic"))
player.scripts.OnEvent(player, "UNIT_PORTRAIT_UPDATE", "player")
assert(face.texCoord[1] == 0.15 and face.width == player.height - 2 * edge)
assert(engine.Layout:ApplyLayout("aurochs"))
player.scripts.OnEvent(player, "UNIT_PORTRAIT_UPDATE", "player")
assert(face.texCoord[1] == 0.15 and face.width == player.height - 2 * edge)
assert(anchor(player.health, "TOPLEFT")[4] == 2 * edge + face.width)
target.scripts.OnEvent(target, "UNIT_PORTRAIT_UPDATE", "target")
state.names.target = "Second"
target.portrait.texture = "kept"
target.scripts.OnEvent(target, "UNIT_PORTRAIT_UPDATE", "player")
state.names.target = "First"
assert(target.portrait.texture == "kept", "another unit's portrait event is ignored")
set("units.player.showPortrait", false)
assert(face.hidden and anchor(player.health, "TOPLEFT")[4] == edge)

-- Combat feedback shows on the portrait only, and fades.
local feedback = player.feedback
player.scripts.OnEvent(player, "UNIT_COMBAT", "player", "WOUND", 0, 1234)
assert(feedback.hidden, "no feedback without a portrait")
set("units.player.showPortrait", true)
player.scripts.OnEvent(player, "UNIT_COMBAT", "player", "WOUND", 0, 1234)
assert(feedback.text.text == "-1234" and not feedback.hidden and feedback.scripts.OnUpdate)
feedback.scripts.OnUpdate(feedback, 1)
assert(not feedback.hidden and feedback.alpha < 1)
feedback.scripts.OnUpdate(feedback, 0.3)
assert(feedback.hidden and not feedback.scripts.OnUpdate)
player.scripts.OnEvent(player, "UNIT_COMBAT", "player", "HEAL", 0, secret)
assert(feedback.text.text == "secret:+%d", "restricted amounts go to the client as they are")
local numberSize = feedback.text.font[2]
player.scripts.OnEvent(player, "UNIT_COMBAT", "player", "DODGE", 0, 0)
assert(feedback.text.text == "Dodge" and feedback.text.font[2] < numberSize, "words smaller, to fit the portrait")
player.scripts.OnEvent(player, "UNIT_COMBAT", "player", "ENERGIZE", 0, 5)
assert(feedback.text.text == "Dodge")
player.scripts.OnEvent(player, "UNIT_COMBAT", "target", "WOUND", 0, 9)
assert(feedback.text.text == "Dodge", "another unit's combat is not the player's")
set("units.player.showCombatFeedback", false)
player.scripts.OnEvent(player, "UNIT_COMBAT", "player", "WOUND", 0, 7)
assert(feedback.text.text == "Dodge")
set("units.player.showCombatFeedback", true)
player:Hide()
assert(feedback.hidden, "hiding the frame stops its feedback")
player:Show()

-- The detail row: level (colored, with its classification), leader, raid
-- group, quest boss, PvP with the player's timer, threat and role.
state.level, state.classification = { player = 60, target = 62 }, {}
env.UnitLevel = function(unit) return state.level[unit] end
env.GetCreatureDifficultyColor = function(level) return { r = 1, g = level > 60 and 0.5 or 1, b = 0 } end
env.UnitClassification = function(unit) return state.classification[unit] or "normal" end
env.UnitIsGroupLeader = function(unit) return state.leader == unit end
env.UnitIsGroupAssistant = function(unit) return state.assistant == unit end
env.UnitInRaid = function() return state.raid and 3 or nil end
env.GetRaidRosterInfo = function(index) return "Name", 0, index == 3 and 5 or 1 end
env.UnitIsQuestBoss = function(unit) return state.quest == unit end
env.UnitIsPVP = function() return state.pvp or false end
env.IsPVPTimerRunning = function() return state.pvpTimer ~= nil end
env.GetPVPTimer = function() return state.pvpTimer end
local function details(frame, event, unit)
    frame.scripts.OnEvent(frame, event or "UNIT_LEVEL", unit or frame.unit)
    return frame.detailText.text
end
-- Without a portrait the level is in the row (the badge test is below).
set("units.player.showPortrait", false)
set("units.target.showPortrait", false)
assert(details(player) == "60", "the player's own level is not colored")
assert(anchor(player.detailText, "TOPLEFT")[3] == "BOTTOMLEFT" and player.detailText.justifyH == "LEFT")
assert(target.detailText.justifyH == "RIGHT", "the row leans to the portrait's side")
state.classification.target, state.quest = "elite", "target"
assert(details(target) == "|cffff800062|r Elite  Quest")
state.level.target, state.classification.target = -1, "worldboss"
assert(details(target, "UNIT_CLASSIFICATION_CHANGED") == "Boss  Quest")
state.level.target, state.classification.target, state.quest = secret, nil, nil
assert(details(target) == "", "a restricted level is left out")
state.level.target = 62
state.leader = "player"
assert(details(player, "PARTY_LEADER_CHANGED") == "60  Leader")
state.raid = true
assert(details(player, "GROUP_ROSTER_UPDATE") == "60  Leader  Group 5")
state.leader, state.assistant, state.raid = nil, "player", nil
assert(details(player, "GROUP_ROSTER_UPDATE") == "60  Assist")
state.assistant = nil
state.pvp, state.pvpTimer = true, 125000
assert(details(player, "UNIT_FACTION") == "60  PvP 2:05" and player.pvpClock.scripts.OnUpdate)
assert(details(target, "UNIT_FACTION") == "|cffff800062|r  PvP", "only the player's timer shows")
state.pvpTimer = 124000
player.pvpClock.scripts.OnUpdate(player.pvpClock, 0.5)
assert(player.detailText.text == "60  PvP 2:05", "the timer ticks once a second")
player.pvpClock.scripts.OnUpdate(player.pvpClock, 0.6)
assert(player.detailText.text == "60  PvP 2:04")
for _, key in ipairs({ "showLevel", "showLeader", "showGroup", "showPvP" }) do set("units.player." .. key, false) end
assert(player.detailText.hidden and not player.pvpClock.scripts.OnUpdate, "no row and no clock without details")
for _, key in ipairs({ "showLevel", "showLeader", "showGroup", "showPvP" }) do set("units.player." .. key, true) end
assert(player.pvpClock.scripts.OnUpdate)
state.pvpTimer = nil
assert(details(player, "UNIT_FACTION") == "60  PvP" and not player.pvpClock.scripts.OnUpdate)
state.pvp = nil
assert(pet.detailText.hidden, "the pet has no details by default")

set("units.target.showThreat", true)
env.UnitCanAttack = function() return true end
state.threat = 87.6
env.UnitDetailedThreatSituation = function() return true, 3, state.threat end
env.UnitThreatSituation = function() return state.situation end
assert(details(target, "UNIT_THREAT_LIST_UPDATE") == "|cffff800062|r  Threat 88%")
state.threat, state.situation = secret, 2
assert(details(target, "UNIT_THREAT_SITUATION_UPDATE") == "|cffff800062|r  Losing aggro")
set("units.target.showThreat", false)
set("units.player.showRole", true)
state.role = "TANK"
env.UnitGroupRolesAssigned = function() return state.role end
env.GetPartyAssignment = function(kind) return kind == "MAINTANK" end
assert(details(player, "PLAYER_ROLES_ASSIGNED") == "60  Tank  Main tank")
set("units.player.showRole", false)

-- With a portrait the level is a badge on its bottom outer corner, with
-- ElvUI's short marks; the row keeps the rest.
set("units.player.showPortrait", true)
set("units.target.showPortrait", true)
state.classification.target = "elite"
details(player)
local badge = player.levelBadge
assert(not badge.hidden and badge.text.text == "60" and player.detailText.text == "")
assert(anchor(badge, "BOTTOMLEFT")[2] == player.portrait, "the player's badge sits on the portrait's outer corner")
do -- inside the portrait border's ring, not over it (Aurochs)
    local theme = engine.Appearance:Get(nil, "theme")
    local horned = engine.Appearance:Get(nil, "hornPlayer")
    assert(engine.Appearance:Set(nil, "theme", "aurochs") and engine.Appearance:Set(nil, "hornPlayer", false))
    player.scripts.OnEvent(player, "UNIT_PORTRAIT_UPDATE", "player")
    local inset = engine.Theme:BorderInset(player)
    local point = anchor(badge, "BOTTOMLEFT")
    assert(inset > 0 and point[4] == inset and point[5] == inset, "inside the ring")
    assert(engine.Appearance:Set(nil, "hornPlayer", horned) and engine.Appearance:Set(nil, "theme", theme))
end
assert(details(target) == "" and target.levelBadge.text.text == "|cffff800062|r+")
assert(anchor(target.levelBadge, "BOTTOMRIGHT")[2] == target.portrait)
state.level.target, state.classification.target = -1, "worldboss"
details(target, "UNIT_CLASSIFICATION_CHANGED")
assert(target.levelBadge.text.text == "??")
-- The Aurochs theme: horns on the frame already say boss (as Blizzard's
-- dragon), so no mark and no badge.
assert(engine.Appearance:Set(nil, "theme", "aurochs"))
assert(target.levelBadge.text.text == "??", target.levelBadge.text.text)
-- Without horns it draws the head badge in place of the short mark (and in
-- the detail row in place of the word), by classification.
assert(engine.Appearance:Set(nil, "hornTarget", false))
assert(target.levelBadge.text.text:find("^%?%? |T.-BadgeEmber:0|t$"), target.levelBadge.text.text)
state.level.target = 62
for classification, file in pairs({ elite = "BadgeGold", rare = "BadgeSilver", rareelite = "BadgeMixed" }) do
    state.classification.target = classification
    details(target, "UNIT_CLASSIFICATION_CHANGED")
    assert(target.levelBadge.text.text == "|cffff800062|r |T" .. engine.Theme.BADGES[classification] .. ":0|t")
    assert(engine.Theme.BADGES[classification]:find(file .. "$"))
end
set("units.target.showPortrait", false)
state.classification.target = "rareelite"
assert(details(target) == "|cffff800062|r |T" .. engine.Theme.BADGES.rareelite .. ":0|t")
set("units.target.showPortrait", true)
assert(engine.Appearance:Set(nil, "hornTarget", true))
assert(engine.Appearance:Set(nil, "theme", "flat"))
assert(target.levelBadge.text.text == "|cffff800062|rR+", "Flat keeps the marks")
state.level.target = secret
details(target)
assert(target.levelBadge.hidden, "a restricted level shows no badge")
state.level.target, state.classification.target = 62, nil
state.leader = "player"
assert(details(player, "PARTY_LEADER_CHANGED") == "Leader" and badge.text.text == "60")
state.leader = nil
set("units.player.showLevel", false)
assert(badge.hidden, "Level off hides the badge")
set("units.player.showLevel", true)
assert(not badge.hidden)

-- Status icons on the portrait's bottom inner corner, opposite the level.
local icons = player.statusIcons
env.IsResting = function() return state.resting or false end
state.resting = true
player.scripts.OnEvent(player, "PLAYER_UPDATE_RESTING")
assert(not icons.resting.hidden and icons.resting.texture:find("bedtime.tga", 1, true))
assert(icons.resting.points[1][1] == "BOTTOMRIGHT" and icons.resting.points[1][2] == player.portrait
    and icons.resting.points[1][4] == -1 and icons.resting.points[1][5] == 1)
state.combat = true
player.scripts.OnEvent(player, "PLAYER_REGEN_DISABLED")
assert(not icons.combat.hidden and icons.resting.hidden and icons.combat.texture:find("swords.tga", 1, true))
state.combat = false
player.scripts.OnEvent(player, "PLAYER_REGEN_ENABLED")
assert(icons.combat.hidden and not icons.resting.hidden)
set("units.player.showRoleIcon", true)
assert(icons.role.texture:find("shield.tga", 1, true) and icons.role.points[1][4] == -16, "the next one outward")
state.role = "NONE"
player.scripts.OnEvent(player, "PLAYER_ROLES_ASSIGNED")
assert(icons.role.hidden)
set("units.player.showRoleIcon", false)
state.resting = nil
player.scripts.OnEvent(player, "PLAYER_UPDATE_RESTING")
assert(icons.resting.hidden)

set("units.target.showStateIcons", true)
local stateIcon = target.statusIcons.state
env.GetReadyCheckStatus = function() return "ready" end
target.scripts.OnEvent(target, "READY_CHECK")
assert(not stateIcon.hidden and stateIcon.texture:find("ReadyCheck-Ready", 1, true))
assert(stateIcon.points[1][1] == "BOTTOMLEFT" and stateIcon.points[1][2] == target.portrait
    and stateIcon.points[1][4] == 1, "the target's icons start at its portrait's inner (left) corner")
target.scripts.OnEvent(target, "READY_CHECK_FINISHED")
assert(stateIcon.hidden)
env.C_IncomingSummon = { IncomingSummonStatus = function() return state.summon end }
state.summon = 1
target.scripts.OnEvent(target, "INCOMING_SUMMON_CHANGED", "target")
assert(not stateIcon.hidden and stateIcon.atlas == "Raid-Icon-SummonPending")
state.summon = 0
env.UnitHasIncomingResurrection = function() return state.rez or false end
state.rez = true
target.scripts.OnEvent(target, "INCOMING_RESURRECT_CHANGED", "target")
assert(stateIcon.texture:find("Raid-Icon-Rez", 1, true))
state.rez = nil
env.UnitPhaseReason = function() return state.phase end
state.phase = 2
target.scripts.OnEvent(target, "UNIT_PHASE", "target")
assert(not stateIcon.hidden and stateIcon.texture:find("UI-PhasingIcon", 1, true))
state.phase = nil
target.scripts.OnEvent(target, "UNIT_PHASE", "target")
assert(stateIcon.hidden)
set("units.target.showStateIcons", false)

-- Forever: C_PetInfo.GetPetHappiness and Blizzard's happiness atlases.
env.C_PetInfo = { GetPetHappiness = function() return state.happiness end }
state.happiness = 3
pet.scripts.OnEvent(pet, "UNIT_HAPPINESS", "pet")
assert(not pet.statusIcons.happiness.hidden and pet.statusIcons.happiness.atlas == "UI-PetHappiness")
state.happiness = 1
pet.scripts.OnEvent(pet, "UNIT_HAPPINESS", "pet")
assert(pet.statusIcons.happiness.atlas == "UI-PetMad")
-- Older clients: the global, and the old texture where the atlas is unknown.
env.C_PetInfo = nil
local setAtlas = client.methods.SetAtlas
client.methods.SetAtlas = function() error("unknown atlas") end
env.GetPetHappiness = function() return state.happiness end
state.happiness = 3
pet.scripts.OnEvent(pet, "UNIT_HAPPINESS", "pet")
assert(not pet.statusIcons.happiness.hidden and pet.statusIcons.happiness.texCoord[1] == 0)
client.methods.SetAtlas = setAtlas
state.happiness = secret
pet.scripts.OnEvent(pet, "UNIT_HAPPINESS", "pet")
assert(pet.statusIcons.happiness.hidden)

-- Highlights: a red border with aggro, a wash under the pointer.
set("units.target.highlightAggro", true)
state.situation = 3
target.scripts.OnEvent(target, "UNIT_THREAT_SITUATION_UPDATE", "target")
for _, line in ipairs(target.highlight.edges) do assert(not line.hidden) end
state.situation = 1
target.scripts.OnEvent(target, "UNIT_THREAT_SITUATION_UPDATE", "target")
for _, line in ipairs(target.highlight.edges) do assert(line.hidden) end
target.scripts.OnEnter(target)
assert(target.highlight.wash.hidden, "the wash is off by default")
target.scripts.OnLeave(target)
set("units.target.highlightMouseover", true)
target.scripts.OnEnter(target)
assert(not target.highlight.wash.hidden)
target.scripts.OnLeave(target)
assert(target.highlight.wash.hidden)
set("units.target.highlightAggro", false)
set("units.target.highlightMouseover", false)
state.situation = nil

-- Prediction from readable values: heals fill only missing health and heal
-- absorbs eat them first; lost maximum health narrows the bar.
local overlays = player.prediction
state.heals, state.absorbs, state.healAbsorbs = 30, 20, 10
env.UnitGetIncomingHeals = function() return state.heals end
env.UnitGetTotalAbsorbs = function() return state.absorbs end
env.UnitGetTotalHealAbsorbs = function() return state.healAbsorbs end
player.scripts.OnEvent(player, "UNIT_HEAL_PREDICTION", "player")
assert(overlays.incoming.value == 20 and overlays.incoming.maximum == 100 and not overlays.incoming.hidden)
assert(overlays.absorbs.value == 20 and overlays.healAbsorbs.value == 0 and overlays.maxHealthLoss.hidden)
assert(overlays.absorbs.height == 3 and anchor(overlays.absorbs, "TOPRIGHT"))
state.heals, state.healAbsorbs = 5, 50
player.scripts.OnEvent(player, "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "player")
assert(overlays.incoming.value == 0 and overlays.healAbsorbs.value == 40, "heal absorbs never pass health")
state.heals, state.healAbsorbs = 30, 10
state.absorbs = secret
player.scripts.OnEvent(player, "UNIT_ABSORB_AMOUNT_CHANGED", "player")
assert(overlays.incoming.hidden and overlays.absorbs.hidden, "restricted without a calculator: nothing is guessed")
state.absorbs = 20
local wide = player.auro.healthWidth
env.GetUnitTotalModifiedMaxHealthPercent = function() return state.loss or 0 end
state.loss = 0.25
player.scripts.OnEvent(player, "UNIT_MAX_HEALTH_MODIFIERS_CHANGED", "player")
assert(not overlays.maxHealthLoss.hidden and overlays.maxHealthLoss.value == 0.25)
assert(anchor(player.health, "BOTTOMRIGHT")[4] == -player.auro.healthRight - wide * 0.25)
assert(overlays.incoming.width == wide * 0.75)
set("units.player.predictMaxLoss", false)
assert(overlays.maxHealthLoss.hidden and anchor(player.health, "BOTTOMRIGHT")[4] == -player.auro.healthRight)
set("units.player.predictMaxLoss", true)
set("units.player.predictAbsorbs", false)
assert(overlays.absorbs.hidden and not overlays.incoming.hidden)
set("units.player.predictAbsorbs", true)
set("units.player.showPrediction", false)
assert(overlays.incoming.hidden and overlays.maxHealthLoss.hidden)
assert(anchor(player.health, "BOTTOMRIGHT")[4] == -player.auro.healthRight)
assert(engine:SetOption("AuroFrames", "units.player.predictIncoming", false) == nil,
    "prediction parts wait for Health prediction")
set("units.player.showPrediction", true)
assert(not overlays.incoming.hidden and overlays.maxHealthLoss.value == 0.25)
state.loss = nil
player.scripts.OnEvent(player, "UNIT_MAX_HEALTH_MODIFIERS_CHANGED", "player")
set("units.player.showPortrait", false)
assert(engine:SetOption("AuroFrames", "units.player.showCombatFeedback", false) == nil,
    "combat feedback waits for the portrait")
assert(engine:SetOption("AuroFrames", "units.target.showGroup", true) == nil, "raid group is the player's only")
set("units.player.showPortrait", true)

-- HoT and DoT estimates (FRM-15b): heals on by default, damage off; your
-- own effects from the unit's auras, amounts from the spell text read once
-- per spell id; restricted values and other client languages show nothing.
-- Where auras are restricted, the cast ledger times your own casts.
local driver = UnitFrame.Estimates.driver
assert(player.estimates and target.estimates and driver.scripts.OnUpdate, "your heals over time are on by default")
assert(profile().units.player.estimateHots == true and profile().units.target.estimateDots == false)
state.auras, state.described = { player = {}, target = {} }, {}
local texts = { [139] = "Heals the target for 32 over 12 sec.",
    [774] = "Heals the target for 10 every 3 sec for 12 sec.",
    [589] = "A word of darkness that causes 36 Shadow damage over 18 sec.",
    [1459] = "Increases the target's Intellect by 3 for 30 min." }
env.C_Spell = env.C_Spell or {}
env.C_Spell.GetSpellDescription = function(id)
    state.described[id] = (state.described[id] or 0) + 1
    return texts[id]
end
env.C_UnitAuras = { GetAuraDataByIndex = function(unit, index, filter)
    local found = 0
    for _, aura in ipairs(state.auras[unit] or {}) do
        if filter:find(aura.harmful and "HARMFUL" or "HELPFUL", 1, true) then
            found = found + 1
            if found == index then return aura.data end
        end
    end
end }
local function tick(frame, unit)
    frame.scripts.OnEvent(frame, "UNIT_AURA", unit)
    driver.scripts.OnUpdate(driver, 1)
end
local started = state.now
set("units.player.estimateHots", true)
local hots = player.estimates.hots
assert(driver.scripts.OnUpdate and hots.hidden, "nothing to estimate yet")
state.auras.player = { { data = { spellId = 139, expirationTime = started + 12 } },
    { data = { spellId = 1459, expirationTime = started + 1800 } } }
tick(player, "player")
assert(not hots.hidden and hots.value == 32 and hots.maximum == 100, "32 over 12 sec, all to come")
state.now = started + 4
driver.scripts.OnUpdate(driver, 1)
assert(hots.value == 24, "three of four ticks left")
state.auras.player[2] = { data = { spellId = 774, expirationTime = state.now + 12 } }
tick(player, "player")
assert(hots.value == 64 and state.described[139] == 1 and state.described[774] == 1,
    "every form adds up; each spell's text is read once")
assert(player.estimates.dots.hidden, "damage over time stays off")
state.auras.player[1].data = { spellId = secret, expirationTime = started + 12 }
state.auras.player[2].data = { spellId = 774, expirationTime = secret }
tick(player, "player")
assert(hots.hidden, "restricted spell ids and times are skipped")
state.auras.player = { { data = secret } }
tick(player, "player")
assert(hots.hidden and #state.errors == 0, "a restricted aura is skipped")
state.auras.player = { { data = { spellId = 139, expirationTime = state.now + 12 } } }
env.GetLocale = function() return "deDE" end
tick(player, "player")
assert(hots.hidden, "other client languages show nothing")
env.GetLocale = function() return "enUS" end
tick(player, "player")
assert(not hots.hidden and hots.value == 32)
-- The cast ledger: in combat the aura lookups fail, so your casts are timed.
local Estimates = UnitFrame.Estimates
assert(Estimates.Parse("Restores 2148 health over 30 sec. Must remain seated while eating.") == nil
    and Estimates.Parse("Restores 2148 health over 30 sec.").heals, "food and drink are not counted")
local casts = Estimates.casts
local readAura = env.C_UnitAuras.GetAuraDataByIndex
env.C_UnitAuras.GetAuraDataByIndex = function() error("auras are secret") end
env.UnitGUID = function(unit) return (state.guids or {})[unit] end
env.UnitCanAssist = function(_, unit) return unit ~= "target" end
state.guids = { player = "Player-1", target = secret }
tick(player, "player")
assert(hots.hidden, "restricted auras and nothing cast: nothing shown")
casts.scripts.OnEvent(casts, "UNIT_SPELLCAST_SENT", "party1", "player", "cast-0", 774)
casts.scripts.OnEvent(casts, "UNIT_SPELLCAST_SUCCEEDED", "party1", "cast-0", 774)
assert(next(Estimates.ledger) == nil, "others' casts are not noted")
local cast0 = state.now
casts.scripts.OnEvent(casts, "UNIT_SPELLCAST_SENT", "player", "player", "cast-1", 774)
casts.scripts.OnEvent(casts, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 774)
driver.scripts.OnUpdate(driver, 1)
assert(not hots.hidden and hots.value == 40, "10 every 3 sec for 12 sec, all to come")
state.now = cast0 + 4
driver.scripts.OnUpdate(driver, 1)
assert(hots.value == 30, "three ticks left")
-- A recast carries over up to 30 % of the length: 3.6 of the 8 seconds left.
casts.scripts.OnEvent(casts, "UNIT_SPELLCAST_SENT", "player", secret, "cast-2", 774)
casts.scripts.OnEvent(casts, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast-2", 774)
driver.scripts.OnUpdate(driver, 1)
assert(hots.value == 50, "a restricted target name and an enemy target: the heal is yours, five ticks")
state.now = cast0 + 20
tick(player, "player")
assert(hots.hidden and Estimates.ledger["Player-1"] == nil, "ended effects are dropped")
casts.scripts.OnEvent(casts, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast-3", 774)
state.dead = true
driver.scripts.OnUpdate(driver, 1)
tick(player, "player")
assert(hots.hidden and Estimates.ledger["Player-1"] == nil, "death clears the ledger")
state.dead = nil
-- Damage over time on an enemy whose GUID is restricted: kept for the target.
casts.scripts.OnEvent(casts, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast-4", 589)
assert(Estimates.ledger.target and Estimates.ledger.target[589], "the target's damage over time")
casts.scripts.OnEvent(casts, "PLAYER_TARGET_CHANGED")
assert(Estimates.ledger.target == nil, "dropped when the target changes")
-- A failed or interrupted cast leaves nothing waiting; someone else's does not count.
casts.scripts.OnEvent(casts, "UNIT_SPELLCAST_SENT", "player", "player", "cast-5", 774)
casts.scripts.OnEvent(casts, "UNIT_SPELLCAST_FAILED", "party1", "cast-5", 774)
assert(Estimates.pending["cast-5"])
casts.scripts.OnEvent(casts, "UNIT_SPELLCAST_INTERRUPTED", "player", "cast-5", 774)
casts.scripts.OnEvent(casts, "UNIT_SPELLCAST_FAILED", "player", secret, 774)
assert(next(Estimates.pending) == nil, "nothing left waiting")
-- The group changed: tokens may name someone else, GUIDs do not.
for _, key in ipairs({ "party1", "raid12", "focus", "Player-1" }) do Estimates.ledger[key] = { [774] = {} } end
casts.scripts.OnEvent(casts, "GROUP_ROSTER_UPDATE")
assert(Estimates.ledger.party1 == nil and Estimates.ledger.raid12 == nil)
assert(Estimates.ledger.focus and Estimates.ledger["Player-1"], "only the group's tokens")
casts.scripts.OnEvent(casts, "PLAYER_FOCUS_CHANGED")
assert(Estimates.ledger.focus == nil and Estimates.ledger["Player-1"], "the focus's when it changes")
Estimates.ledger["Player-1"] = nil
env.C_UnitAuras.GetAuraDataByIndex = readAura
env.UnitGUID, env.UnitCanAssist, state.guids = nil, nil, nil
assert(#state.errors == 0, state.errors[1])

assert(engine:SetOption("AuroFrames", "units.player.estimateDots", true) == nil, "no damage over time on yourself")
set("units.target.estimateDots", true)
state.auras.target = { { harmful = true, data = { spellId = 589, expirationTime = state.now + 18 } },
    { data = { spellId = 139, expirationTime = state.now + 12 } } }
tick(target, "target")
local dots = target.estimates.dots
assert(not dots.hidden and dots.value == 36 and dots.height == target.auro.healthHeight / 2)
assert(not target.estimates.hots.hidden and target.estimates.hots.value == 32, "your heals over time there too")
set("units.player.estimateHots", false)
set("units.target.estimateDots", false)
assert(hots.hidden and dots.hidden)
state.now, state.auras = started, nil
env.C_UnitAuras, env.C_Spell.GetSpellDescription = nil, nil

-- Unavailable units clear every part.
state.exists.focus = false
focus.scripts.OnEvent(focus, "PLAYER_FOCUS_CHANGED")
assert(focus.portrait.texture == nil and focus.detailText.text == "" and focus.prediction.incoming.hidden)
state.exists.focus = nil
focus.scripts.OnEvent(focus, "PLAYER_FOCUS_CHANGED")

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
options.rows[1].switch:Click()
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
env.Enum = env.Enum or {}
env.Enum.UnitIncomingHealClampMode = { MissingHealth = 1 }
env.Enum.UnitDamageAbsorbClampMode = { MaximumHealth = 2 }
env.CreateUnitHealPredictionCalculator = function()
    local calc = {}
    function calc:SetIncomingHealClampMode(mode) self.heal = mode end
    function calc:SetDamageAbsorbClampMode(mode) self.absorb = mode end
    function calc:GetMaximumHealth() return 100 end
    function calc:GetIncomingHeals() return secret end
    function calc:GetDamageAbsorbs() return 15 end
    function calc:GetHealAbsorbs() return 5 end
    return calc
end
env.UnitGetDetailedHealPrediction = function(unit, healer, calc) calc.unit, calc.healer = unit, healer end
engine, frames = boot()
hidden = engine.Cleaner.hiddenParent
assert(env.AuroEngineDB == saved)
player, target = env.AuroFramesPlayer, env.AuroFramesTarget
assert(player.width == 220 and point(player)[4] == -300 and target.valueText.text == "40%")
-- The client's calculator takes restricted amounts as they are.
player.scripts.OnEvent(player, "UNIT_HEAL_PREDICTION", "player")
assert(player.prediction.incoming.value == secret and not player.prediction.incoming.hidden)
assert(player.prediction.absorbs.value == 15 and player.prediction.healAbsorbs.value == 5)

-- Profiles switch live; a new profile starts with AuroFrames off.
assert(engine:CreateProfile("Second"))
assert(not engine:IsModuleEnabled("AuroFrames") and env.PlayerFrame:GetParent() == env.UIParent)
env.SlashCmdList.AUROENGINE("frames enable")
assert(player.width == 260 and point(player)[4] == -280 and target.valueText.text == "40 / 100")
assert(engine:SetProfile("Default"))
assert(player.width == 220 and point(player)[4] == -300)
state.combat = true
assert(not engine:SetProfile("Second") and player.width == 220)
state.combat = false

-- Damaged settings return to their defaults instead of stopping the module.
local data = saved.namespaces.AuroFrames.profiles.Default
data.units.player.width, data.units.pet.display, data.positions.focus = 9999, "nonsense", { x = "far" }
data.units.target.powerHeight, data.textStyle = 70, "comic"
data.units.player.showLevel = "yes"
local fixed = frames:Repair(data)
assert(#fixed == 6 and data.units.player.showLevel == true and data.units.player.width == 260 and data.units.pet.display == "auro")
assert(data.positions.focus.point == "BOTTOMLEFT" and data.units.target.powerHeight == 10 and data.textStyle == "blizzard")

print("AuroFrames: solo frames, formats, colors, status, frame types, vehicle, tooltips, fader, anchored "
    .. "positions, settings, combat deferral, reload, profiles, repair, portraits, details, icons, "
    .. "highlights and prediction passed")

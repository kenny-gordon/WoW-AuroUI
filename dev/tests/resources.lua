-- M5d part 3: AuroFrames' class resources: the point strip (combo points,
-- holy power) with restricted values, the druid's mana while shapeshifted,
-- the shaman's secure totem buttons, settings, the player frame's type,
-- vehicles, repair, combat deferral and turning the module off.
-- Usage: lua dev/tests/resources.lua
local client = dofile("dev/tests/support/client.lua")
local secret = setmetatable({}, { __tostring = function() return "secret" end })

-- A Forever-like client for one class. Powers by Enum.PowerType number.
local function newClient(class)
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.SlashCmdList = {}
    env.IsLoggedIn = function() return false end
    env.print = function() end
    local state = { combat = false, errors = {}, now = 100, class = class, powerType = 0, vehicle = false,
        power = { [0] = 400, [4] = 3, [9] = 2 }, max = { [0] = 1000, [4] = 5, [9] = 5 }, totems = {} }
    if class == "ROGUE" then state.powerType = 3 end
    if class ~= "ROGUE" and class ~= "DRUID" then state.max[4] = 0 end
    if class ~= "PALADIN" then state.max[9] = 0 end
    env.InCombatLockdown = function() return state.combat end
    env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
    env.GetTime = function() return state.now end
    env.C_Timer = { After = function() end }
    env.UIParent = client.widget("Frame", "UIParent")
    env.UIParent.width, env.UIParent.height = 1000, 600
    client.install(env)
    local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
    env.LibStub = function(name, silent)
        if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
        return { Secret = { IsSecret = function(value) return value == secret end } }
    end
    client.methods.SetAlpha = function(self, value) self.alpha = value end
    client.methods.SetWordWrap = function() end
    -- Bars take a restricted value as it is, as the client's do.
    local setValue = client.methods.SetValue
    client.methods.SetValue = function(self, value)
        if value == secret then self.value = secret; return end
        return setValue(self, value)
    end
    client.methods.SetCooldown = function(self, start, duration) self.cooldown = { start, duration } end
    client.methods.Clear = function(self) self.cooldown = nil end
    client.methods.SetTexture = function(self, texture) self.texture = texture end
    client.methods.RegisterForClicks = function(self, ...) self.clicks = { ... } end
    env.UnitExists = function() return true end
    env.UnitHealth, env.UnitHealthMax = function() return 100 end, function() return 100 end
    env.UnitHealthMissing = function() return 0 end
    env.UnitPower = function(_, power) return state.power[power or state.powerType] or 20 end
    env.UnitPowerMax = function(_, power) return state.max[power or state.powerType] or 50 end
    env.UnitPowerType = function() return state.powerType, "MANA" end
    env.UnitHasVehicleUI = function() return state.vehicle end
    env.GetTotemInfo = function(slot)
        local totem = state.totems[slot]
        if not totem then return false, "", 0, 0, nil end
        return totem.have, totem.name, totem.start, totem.duration, totem.icon
    end
    env.UnitName = function(unit) return unit end
    env.GetUnitName = env.UnitName
    env.UnitIsUnit = function(a, b) return a == b end
    env.UnitIsPlayer = function(unit) return unit == "player" end
    env.UnitClass = function() return "Class", state.class end
    env.UnitReaction = function() return 2 end
    env.UnitIsConnected = function() return true end
    for _, query in ipairs({ "UnitIsTapDenied", "UnitIsGhost", "UnitIsFeignDeath", "UnitIsDeadOrGhost",
        "UnitIsAFK", "UnitIsDND" }) do
        env[query] = function() return false end
    end
    env.RAID_CLASS_COLORS = { [class] = { r = 0.5, g = 0.5, b = 0.5 } }
    env.FACTION_BAR_COLORS = { [2] = { r = 0.9, g = 0.1, b = 0.2 } }
    env.PowerBarColor = { MANA = { r = 0, g = 0, b = 1 }, HOLY_POWER = { r = 0.9, g = 0.8, b = 0.4 } }
    env.UnitCastingInfo, env.UnitChannelInfo = function() end, function() end
    env.RegisterUnitWatch = function(frame) frame:Show() end
    env.UnregisterUnitWatch = function() end
    env.RegisterAttributeDriver, env.UnregisterAttributeDriver = function() end, function() end
    env.CreateColor = function(r, g, b, a) return { r, g, b, a } end
    for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "BuffFrame", "DebuffFrame" }) do
        env[name] = client.widget("Frame", name, env.UIParent)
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
    for _, file in ipairs({ "Frame", "Cast", "PlayerAuras", "ClassResources", "Groups", "Bosses", "FlagCarriers", "RaidTools", "Fader", "Core" }) do
        load("AuroFrames/" .. file .. ".lua", "AuroFrames", frames)
    end
    engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
    engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
    local function set(key, value)
        local ok, failure = engine:SetOption("AuroFrames", key, value)
        assert(ok, failure)
    end
    local function fire(event, ...)
        local holder = env.AuroFramesClassResources
        holder.scripts.OnEvent(holder, event, ...)
    end
    local function afterCombat()
        state.combat = false
        engine.events.scripts.OnEvent(engine.events, "PLAYER_REGEN_ENABLED")
    end
    return env, state, engine, frames, set, fire, afterCombat
end

local function near(a, b) return math.abs(a - b) < 0.001 end

-- Rogue: five combo point squares above the player frame ------------------------------------------

local env, state, engine, frames, set, fire, afterCombat = newClient("ROGUE")
assert(not env.AuroFramesClassResources, "nothing while AuroFrames is off")
assert(engine:SetModuleEnabled("AuroFrames", true))
local player, holder = env.AuroFramesPlayer, env.AuroFramesClassResources
local strip = holder.strip
assert(holder:GetParent() == player and not holder.hidden and not strip.hidden)
-- Over the bars' side, close to the frame: the combat and resting icons
-- stay over the portrait corner.
local stripLeft = player.auro.barLeft - player.auro.edge
local stripWidth = 260 - stripLeft
assert(strip.points[1][1] == "BOTTOMLEFT" and strip.points[1][2] == player and strip.points[1][3] == "TOPLEFT"
    and near(strip.points[1][4], stripLeft) and strip.points[1][5] == 2 and near(strip.width, stripWidth)
    and strip.height == 8)
local squares = holder.squares
assert(#squares == 5 and near(squares[1].width, (stripWidth - 4) / 5)
    and near(squares[2].points[1][4], (stripWidth - 4) / 5 + 1))
for i = 1, 5 do
    assert(squares[i].fill.minimum == i - 1 and squares[i].fill.maximum == i)
end
-- FRM-36: below the player frame, then back above.
set("classResources.position", "below")
assert(strip.points[1][1] == "TOPLEFT" and strip.points[1][2] == player and strip.points[1][3] == "BOTTOMLEFT"
    and strip.points[1][5] == -2)
set("classResources.position", "above")
assert(strip.points[1][1] == "BOTTOMLEFT" and strip.points[1][5] == 2)
-- Each square clamps the same power to its point: full up to 3, empty after.
assert(squares[1].fill.value == 1 and squares[3].fill.value == 3 and squares[4].fill.value == 3)
assert(near(squares[1].fill.barColor[1], 1) and near(squares[1].fill.barColor[2], 0.96))
assert(holder.mana.hidden, "no mana bar for a rogue")
assert(holder.events.UNIT_POWER_FREQUENT == "player" and holder.events.UPDATE_SHAPESHIFT_FORM)
assert(not env.AuroFramesTotem1, "no totems for a rogue")

-- Points come and go, in combat too.
state.combat = true
state.power[4] = 5
fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
assert(squares[5].fill.value == 5)
-- A restricted value goes to the squares as it is.
state.power[4] = secret
fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
assert(squares[1].fill.value == secret and squares[5].fill.value == secret)
state.power[4] = 2
-- A sixth point (a talent): a sixth square; back to five, it hides.
state.max[4] = 6
fire("UNIT_MAXPOWER", "player", "COMBO_POINTS")
assert(#squares == 6 and not squares[6].hidden and near(squares[1].width, (stripWidth - 5) / 6))
state.max[4] = 5
fire("UNIT_MAXPOWER", "player", "COMBO_POINTS")
assert(squares[6].hidden)
-- In a vehicle the strip goes.
state.vehicle = true
fire("UNIT_ENTERED_VEHICLE", "player")
assert(strip.hidden)
state.vehicle = false
fire("UNIT_EXITED_VEHICLE", "player")
assert(not strip.hidden)
afterCombat()

-- Settings: the strip's height; without a portrait the corner icons reach
-- under the strip, so it keeps clear of them.
set("classResources.height", 12)
assert(strip.height == 12 and squares[1].height == 12)
set("units.player.showPortrait", false)
assert(strip.points[1][4] == 0 and strip.points[1][5] == 11 and near(strip.width, 260))
set("units.player.showCombatIcons", false)
assert(strip.points[1][5] == 2, "no icons: close to the frame")
set("units.player.showCombatIcons", true)
set("units.player.showPortrait", true)
assert(strip.points[1][5] == 2)
-- In combat a change waits.
state.combat = true
set("classResources.height", 6)
assert(strip.height == 12)
afterCombat()
assert(strip.height == 6)
-- Off, Blizzard's player frame, AuroFrames off: gone and deaf; back on: back.
set("classResources.enabled", false)
assert(holder.hidden and next(holder.events) == nil)
set("classResources.enabled", true)
assert(not holder.hidden and holder.events.UNIT_POWER_FREQUENT)
set("units.player.display", "blizzard")
assert(holder.hidden and next(holder.events) == nil)
set("units.player.display", "auro")
assert(not holder.hidden)
assert(engine:SetModuleEnabled("AuroFrames", false))
assert(holder.hidden and next(holder.events) == nil)
assert(engine:SetModuleEnabled("AuroFrames", true))
assert(not holder.hidden and not strip.hidden)

-- Damaged settings go back to their defaults.
local saved = env.AuroEngineDB.namespaces.AuroFrames.profiles.Default
saved.classResources.height, saved.classResources.totems, saved.classResources.totemSize = 99, "yes", 2
local fixed = frames:Repair(saved)
table.sort(fixed)
assert(table.concat(fixed, ",") == "classResources.height,classResources.totemSize,classResources.totems",
    table.concat(fixed, ","))
assert(saved.classResources.height == 8 and saved.classResources.totems == true and saved.classResources.totemSize == 22)
assert(#state.errors == 0, tostring(state.errors[1]))

-- Druid: combo points in cat form, mana while shapeshifted --------------------------------------------

env, state, engine, frames, set, fire, afterCombat = newClient("DRUID")
assert(engine:SetModuleEnabled("AuroFrames", true))
holder = env.AuroFramesClassResources
local mana
strip, mana = holder.strip, holder.mana
assert(strip.hidden and mana.hidden, "caster form: nothing")
-- Cat form: the mana bar over the bottom of the power bar (four tenths of
-- it, above it in the frame stack, a hairline on top), so the frame keeps
-- its shape; the combo points sit above the frame.
local player = frames.created.player
state.powerType = 3
fire("UPDATE_SHAPESHIFT_FORM")
assert(not mana.hidden and mana.points[1][1] == "BOTTOMLEFT" and mana.points[1][2] == player.power
    and mana.points[2][1] == "BOTTOMRIGHT" and mana.points[2][2] == player.power and mana.height == 4)
assert(mana:GetFrameLevel() > player.power:GetFrameLevel() and mana.line.height > 0)
assert(mana.minimum == 0 and mana.maximum == 1000 and mana.value == 400)
assert(not strip.hidden and strip.points[1][5] == 2 and #holder.squares == 5)
-- Bear form: mana, no combo points.
state.powerType = 1
fire("UPDATE_SHAPESHIFT_FORM")
assert(not mana.hidden and strip.hidden)
-- A restricted power type keeps the last form; restricted mana fills as it is.
state.powerType = secret
state.power[0] = secret
fire("UNIT_POWER_UPDATE", "player", "MANA")
assert(not mana.hidden and strip.hidden and mana.value == secret)
state.power[0] = 400
-- The setting turns the mana bar off; the combo points move down to the frame.
state.powerType = 3
set("classResources.druidMana", false)
assert(mana.hidden and not strip.hidden and strip.points[1][5] == 2)
assert(#state.errors == 0, tostring(state.errors[1]))

-- Paladin: holy power, in its own color ------------------------------------------------------------

env, state, engine, frames, set, fire = newClient("PALADIN")
assert(engine:SetModuleEnabled("AuroFrames", true))
holder = env.AuroFramesClassResources
assert(not holder.strip.hidden and #holder.squares == 5 and holder.squares[2].fill.value == 2)
assert(near(holder.squares[1].fill.barColor[1], 0.9), "Blizzard's holy power color")
state.max[9] = 0
fire("UNIT_MAXPOWER", "player", "HOLY_POWER")
assert(holder.strip.hidden, "no holy power: no strip")

-- Warrior: nothing to show -----------------------------------------------------------------------------

env, state, engine = newClient("WARRIOR")
assert(engine:SetModuleEnabled("AuroFrames", true))
assert(env.AuroFramesClassResources.strip.hidden and env.AuroFramesClassResources.mana.hidden)
assert(#env.AuroFramesClassResources.squares == 0 and not env.AuroFramesTotem1)

-- Shaman: four secure totem buttons ----------------------------------------------------------------------

env, state, engine, frames, set, fire, afterCombat = newClient("SHAMAN")
state.totems[1] = { have = true, name = "Searing Totem", start = 90, duration = 60, icon = 135825 }
assert(engine:SetModuleEnabled("AuroFrames", true))
player = env.AuroFramesPlayer
local buttons = {}
for i = 1, 4 do buttons[i] = env["AuroFramesTotem" .. i] end
assert(env.AuroFramesClassResources.strip.hidden)
-- Blizzard's order: earth, fire, water, air; right-click destroys.
local slots = {}
for i, button in ipairs(buttons) do
    assert(button:GetParent() == player and not button.hidden and button.width == 22)
    assert(button.attributes.type2 == "destroytotem" and button.points[1][4] == (i - 1) * 24
        and button.points[1][5] == 2)
    slots[i] = button.attributes["totem-slot"]
end
assert(table.concat(slots, ",") == "2,1,3,4")
set("classResources.position", "below")
assert(buttons[2].points[1][1] == "TOPLEFT" and buttons[2].points[1][3] == "BOTTOMLEFT"
    and buttons[2].points[1][4] == 24 and buttons[2].points[1][5] == -2)
set("classResources.position", "above")
assert(table.concat(buttons[1].clicks, ",") == "RightButtonUp,RightButtonDown", "down clicks too (key-down setting)")
-- The fire totem shows with the client's countdown; empty slots show nothing.
local fireTotem = buttons[2]
assert(not fireTotem.face.hidden and fireTotem.face.icon.texture == 135825)
assert(fireTotem.face.cooldown.cooldown[1] == 90 and fireTotem.face.cooldown.cooldown[2] == 60)
assert(buttons[1].face.hidden and buttons[3].face.hidden and buttons[4].face.hidden)
-- In combat: a new totem shows, a finished one goes; the buttons stay put.
state.combat = true
state.totems[2] = { have = secret, name = secret, start = secret, duration = secret, icon = secret }
state.totems[1] = nil
fire("PLAYER_TOTEM_UPDATE", 1)
assert(fireTotem.face.hidden and fireTotem.face.cooldown.cooldown == nil and not fireTotem.hidden)
assert(not buttons[1].face.hidden and buttons[1].face.icon.texture == secret, "a restricted totem still shows")
-- Settings wait for combat to end: secure buttons cannot move or hide in it.
set("classResources.totemSize", 30)
assert(buttons[1].width == 22)
afterCombat()
assert(buttons[1].width == 30 and buttons[2].points[1][4] == 32)
set("classResources.totems", false)
assert(buttons[1].hidden and buttons[4].hidden)
set("classResources.totems", true)
assert(not buttons[1].hidden and not buttons[1].face.hidden)
assert(engine:SetModuleEnabled("AuroFrames", false))
assert(buttons[1].hidden)
assert(#state.errors == 0, tostring(state.errors[1]))

print("AuroFrames: class resources: combo points, holy power, restricted values, druid mana and forms, "
    .. "shaman totems, settings, frame types, vehicles, repair and combat passed")

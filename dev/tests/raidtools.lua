-- M5f: AuroFrames' raid tools. The tab and drawer in place of Blizzard's raid
-- manager: secure marker and world marker buttons, the secure tab and Unit /
-- Ground switches (or plain ones out of combat when snippets do not run),
-- checks, pull, convert, everyone assistant and leave, permissions, the
-- visibility driver, fading, the Cleaner hand-off, layout and repair.
-- Usage: lua dev/tests/raidtools.lua
local client = dofile("dev/tests/support/client.lua")

-- One client: full (snippets, world markers, Blizzard's countdown) or bare.
local function start(full)
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.SlashCmdList = {}
    env.IsLoggedIn = function() return false end
    env.print = function() end
    local state = { combat = false, errors = {}, timers = {}, calls = {}, group = false, raid = false,
        leader = false, assist = false, instance = false, everyone = false, members = 0 }
    env.InCombatLockdown = function() return state.combat end
    env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
    env.GetTime = function() return 100 end
    env.C_Timer = { After = function(_, fn) state.timers[#state.timers + 1] = fn end }
    env.UIParent = client.widget("Frame", "UIParent")
    env.UIParent.width, env.UIParent.height = 1000, 600
    client.install(env)
    local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
    env.LibStub = function(name, silent)
        if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
        return { Secret = { IsSecret = function() return false end } }
    end
    client.methods.SetAlpha = function(self, value) self.alpha = value end
    client.methods.SetWordWrap = function() end
    client.methods.RegisterForClicks = function(self, ...) self.clicks = { ... } end
    client.methods.SetDesaturated = function(self, value) self.desaturated = value end
    client.methods.SetFrameStrata = function(self, value) self.strata = value end
    client.methods.SetFrameRef = function(self, key, frame) self.refs = self.refs or {}; self.refs[key] = frame end
    client.methods.GetFrameRef = function(self, key) return self.refs and self.refs[key] end
    for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "BuffFrame", "DebuffFrame",
        "PartyFrame", "CompactPartyFrame", "CompactRaidFrameContainer", "CompactRaidFrameManager",
        "BossTargetFrameContainer" }) do
        env[name] = client.widget("Frame", name, env.UIParent)
    end
    env.UnitExists = function(unit) return unit == "player" end
    env.UnitHealth, env.UnitHealthMax = function() return 100 end, function() return 100 end
    env.UnitHealthMissing = function() return 0 end
    env.UnitPower, env.UnitPowerMax = function() return 20 end, function() return 50 end
    env.UnitPowerType = function() return 0, "MANA" end
    env.UnitName = function(unit) return unit end
    env.GetUnitName = env.UnitName
    env.UnitIsUnit = function(a, b) return a == b end
    env.UnitIsPlayer = function() return true end
    env.UnitClass = function() return "Priest", "PRIEST" end
    env.UnitReaction = function() return 5 end
    env.UnitIsConnected = function() return true end
    env.UnitCanAssist = function() return true end
    for _, query in ipairs({ "UnitIsTapDenied", "UnitIsGhost", "UnitIsFeignDeath", "UnitIsDeadOrGhost",
        "UnitIsAFK", "UnitIsDND" }) do
        env[query] = function() return false end
    end
    env.RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 } }
    env.PowerBarColor = { MANA = { r = 0, g = 0, b = 1 } }
    env.UnitCastingInfo, env.UnitChannelInfo = function() end, function() end
    env.RegisterUnitWatch, env.UnregisterUnitWatch = function() end, function() end
    env.RegisterAttributeDriver, env.UnregisterAttributeDriver = function() end, function() end
    env.IsInGroup = function(category)
        if category == "instance" then return state.instance end
        return state.group
    end
    env.IsInRaid = function() return state.raid end
    env.UnitIsGroupLeader = function() return state.leader end
    env.UnitIsGroupAssistant = function() return state.assist end
    env.GetNumGroupMembers = function() return state.members end
    env.IsEveryoneAssistant = function() return state.everyone end
    env.LE_PARTY_CATEGORY_INSTANCE = "instance"
    local function record(name) return function(...) state.calls[#state.calls + 1] = { name, ... } end end
    env.DoReadyCheck, env.InitiateRolePoll = record("ready"), record("roles")
    env.SetEveryoneIsAssistant = record("everyone")
    env.C_PartyInfo = { ConvertToRaid = record("toRaid"), ConvertToParty = record("toParty"),
        LeaveParty = record("leave") }
    if full then
        env.C_PartyInfo.DoCountdown = record("countdown")
        env.PlaceRaidMarker = function() end
        env.SecureHandlerExecute = function(frame, body)
            assert(client.compile("local self = ...\n" .. body, "snippet", env))(frame)
        end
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
    for _, file in ipairs({ "Frame", "Cast", "PlayerAuras", "ClassResources", "Groups", "Bosses", "FlagCarriers", "RaidTools", "Fader",
        "Core" }) do
        load("AuroFrames/" .. file .. ".lua", "AuroFrames", frames)
    end
    engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
    engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
    return env, state, engine, frames
end

-- A secure click handler's snippet, as the client would run it.
local function runClick(env, button)
    local body = button.attributes._onclick
    assert(client.compile("local self, button, down = ...\n" .. body, "click", env))(button, "LeftButton", false)
end

local function last(state) return state.calls[#state.calls] end

-- The full client -------------------------------------------------------------------------------------

local env, state, engine, frames = start(true)
local function set(key, value)
    local ok, failure = engine:SetOption("AuroFrames", key, value)
    assert(ok, failure)
end
local hidden = engine.Cleaner.hiddenParent
local function fire(event) frames.raidToolsWatcher.scripts.OnEvent(frames.raidToolsWatcher, event) end

assert(not env.AuroFramesRaidTools, "nothing while AuroFrames is off")
assert(engine:SetModuleEnabled("AuroFrames", true))
local tab = env.AuroFramesRaidTools
assert(tab and tab.template == "SecureHandlerClickTemplate" and tab.secure, "a secure tab: snippets run here")
assert(tab.attributes._onclick and tab:GetFrameRef("drawer") == tab.drawer)
assert(tab.drivers.visibility == "[group] show; hide", "shown in a group, in combat too")
assert(tab.points[1][1] == "TOPLEFT" and tab.points[1][4] == 4 and tab.points[1][5] == -184, "the Aurochs spot")
assert(tab.width == 56 and tab.height == 20)
assert(env.CompactRaidFrameManager:GetParent() == hidden, "Blizzard's raid manager parked")
assert(engine.Layout:GetEntry("AuroFrames:raidTools").spec.label == "Raid tools")

-- The marker grids: secure buttons in Blizzard's order.
local drawer = tab.drawer
-- The shared look: an iron rim on the tab and the drawer in Aurochs, none in Flat.
local Theme = engine.Theme
assert(engine.Appearance:Get(nil, "theme") == "aurochs" and Theme:GetEdge(tab):IsShown())
assert(Theme:GetEdge(drawer.panel) and Theme:GetEdge(drawer.panel).width == 1)
assert(engine.Appearance:Set(nil, "theme", "flat") and not Theme:GetEdge(tab):IsShown(), "Flat: no rim")
assert(engine.Appearance:Set(nil, "theme", "aurochs") and Theme:GetEdge(tab):IsShown())
assert(drawer.hidden and #drawer.targets.buttons == 9 and #drawer.world.buttons == 9)
local skull = drawer.targets.buttons[1]
assert(skull.template == "SecureActionButtonTemplate" and skull.attributes.type == "raidtarget")
assert(skull.attributes.marker == 8 and skull.attributes.unit == "target" and skull.attributes.action1 == "toggle")
assert(skull.clicks[1] == "AnyUp" and skull.clicks[2] == "AnyDown")
assert(skull.icon.texture == "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
assert(drawer.targets.buttons[8].attributes.marker == 1, "star last")
local clearTarget = drawer.targets.buttons[9]
assert(clearTarget.attributes.type == "raidtarget" and clearTarget.attributes.action1 == "clear")
local groundSkull = drawer.world.buttons[1]
assert(groundSkull.attributes.type == "worldmarker" and groundSkull.attributes.marker == 8)
assert(groundSkull.attributes.action1 == "set" and groundSkull.attributes.action2 == "clear")
assert(drawer.world.buttons[8].attributes.marker == 5, "the star's world marker")
local clearWorld = drawer.world.buttons[9]
assert(clearWorld.attributes.type == "worldmarker" and clearWorld.attributes.action1 == "clear"
    and clearWorld.attributes.marker == nil, "clear uses the type worldmarker, not world")
-- Two rows: four, then four and clear.
assert(drawer.targets.buttons[5].points[1][5] == -(22 + 2) and drawer.targets.buttons[5].points[1][4] == 0)
assert(clearTarget.points[1][4] == 4 * (22 + 2))

-- The tab: the secure snippet opens and closes the drawer; the chevron follows.
assert(tab.side == "RIGHT" and tab.chevron.texture:find("chevron_right", 1, true))
runClick(env, tab)
assert(not drawer.hidden and tab.chevron.texture:find("chevron_left", 1, true), "open: it points back")
assert(drawer.points[1][1] == "TOPLEFT" and drawer.points[1][3] == "TOPRIGHT", "toward the centre")
runClick(env, tab)
assert(drawer.hidden and tab.chevron.texture:find("chevron_right", 1, true))
runClick(env, tab)
-- Unit / Ground.
assert(not drawer.targets.hidden and drawer.world.hidden)
runClick(env, drawer.groundTab)
assert(drawer.targets.hidden and not drawer.world.hidden and drawer.groundTab.text.textColor[1] == 1)
assert(drawer.unitTab.text.textColor[1] == 0.6)
runClick(env, drawer.unitTab)
assert(not drawer.targets.hidden and drawer.world.hidden)

-- Solo: checks, convert and leave dimmed; target markers usable, world markers not.
local function button(label)
    for _, each in ipairs(frames:RaidToolsButtons(tab)) do
        if each.text and each.text.text == label then return each end
    end
end
local ready, roles, pull = button("Ready"), button("Roles"), button("Pull")
local convert, everyone, leave = button("To raid"), button("All assist"), button("Leave group")
assert(ready and roles and pull and convert and everyone and leave)
assert(ready.alpha == 0.35 and not ready.allowed and leave.alpha == 0.35 and convert.alpha == 0.35)
assert(skull.alpha == 1 and not skull.icon.desaturated and groundSkull.alpha == 0.35 and groundSkull.icon.desaturated)
ready:Click()
assert(#state.calls == 0, "a dimmed button does nothing")
assert(drawer.title.text == "Group" and drawer.count.text == "0/5")

-- A party you lead: everything but everyone-assist (a raid's).
state.group, state.leader, state.members = true, true, 3
fire("GROUP_ROSTER_UPDATE")
assert(ready.allowed and pull.allowed and convert.allowed and leave.allowed and groundSkull.alpha == 1)
assert(not everyone.allowed and drawer.title.text == "Party" and drawer.count.text == "3/5")
assert(not drawer.hidden)
ready:Click()
assert(last(state)[1] == "ready" and drawer.hidden, "a check closes the drawer")
roles:Click()
assert(last(state)[1] == "roles")
pull:Click("LeftButton")
assert(last(state)[1] == "countdown" and last(state)[2] == 10)
pull:Click("RightButton")
assert(last(state)[1] == "countdown" and last(state)[2] == 0, "right-click cancels")
set("raidTools.pull", 15)
pull:Click("LeftButton")
assert(last(state)[2] == 15)
convert:Click()
assert(last(state)[1] == "toRaid")
-- Leave: two clicks; the first arms it for three seconds.
local before = #state.calls
leave:Click()
assert(#state.calls == before and leave.text.text == "Click again to leave")
state.timers[#state.timers]()
assert(leave.text.text == "Leave group", "disarmed after three seconds")
leave:Click()
leave:Click()
assert(last(state)[1] == "leave" and last(state)[2] == nil and leave.text.text == "Leave group")
local leaveInstance = drawer.leaveInstance
assert(leaveInstance.hidden, "no instance group")
state.instance = true
fire("GROUP_ROSTER_UPDATE")
assert(not leaveInstance.hidden)
leaveInstance:Click()
leaveInstance:Click()
assert(last(state)[1] == "leave" and last(state)[2] == "instance")
state.instance = false

-- A raid: convert goes back to a party; everyone-assist toggles; a member
-- without lead cannot mark.
state.raid, state.members = true, 12
fire("GROUP_ROSTER_UPDATE")
assert(drawer.title.text == "Raid" and drawer.count.text == "12/40" and convert.text.text == "To party")
convert:Click()
assert(last(state)[1] == "toParty")
everyone:Click()
assert(last(state)[1] == "everyone" and last(state)[2] == true)
state.everyone = true
everyone:Click()
assert(last(state)[2] == false)
state.leader = false
fire("PARTY_LEADER_CHANGED")
assert(skull.alpha == 0.35 and not ready.allowed and not convert.allowed and leave.allowed)
state.assist = true
fire("PARTY_LEADER_CHANGED")
assert(skull.alpha == 1 and ready.allowed and not convert.allowed, "an assist marks and checks, but cannot convert")
-- In combat the permissions still follow (plain alpha and text).
state.combat, state.assist = true, false
fire("PARTY_LEADER_CHANGED")
assert(skull.alpha == 0.35)
state.combat = false
fire("PLAYER_REGEN_ENABLED")

-- Show when you lead or assist: decided out of combat.
set("raidTools.show", "lead")
assert(tab.drivers.visibility == "hide")
state.assist = true
fire("PARTY_LEADER_CHANGED")
assert(tab.drivers.visibility == "[group] show; hide")
set("raidTools.show", "always")
assert(tab.drivers.visibility == "show")
set("raidTools.show", "group")

-- The layout editor shows the tab with every button lit.
state.assist = false
fire("PARTY_LEADER_CHANGED")
assert(skull.alpha == 0.35)
assert(engine.Layout:SetUnlocked(true))
assert(tab.drivers.visibility == "show" and skull.alpha == 1 and ready.allowed)
assert(engine.Layout:SetUnlocked(false))
assert(tab.drivers.visibility == "[group] show; hide" and skull.alpha == 0.35)

-- Fading the tab: out of combat while closed and not hovered.
assert(drawer.hidden and tab.alpha == 1)
set("raidTools.fade", true)
assert(tab.alpha == 0.3)
runClick(env, tab)
assert(tab.alpha == 1, "open")
runClick(env, tab)
assert(tab.alpha == 0.3)
skull.scripts.OnEnter(skull)
assert(tab.alpha == 1, "hovering a button brings it back")
skull.scripts.OnLeave(skull)
assert(tab.alpha == 0.3)
state.combat = true
fire("PLAYER_REGEN_DISABLED")
assert(tab.alpha == 1, "in combat")
state.combat = false
fire("PLAYER_REGEN_ENABLED")
set("raidTools.fade", false)

-- The open drawer sits above unit frames and gets out of the way.
local closer = drawer.closer
assert(drawer.strata == "DIALOG")
local listed = false
for _, name in ipairs(env.UISpecialFrames) do listed = listed or name == "AuroFramesRaidToolsCloser" end
assert(listed and closer.hidden, "Escape closes it")
runClick(env, tab)
assert(not drawer.hidden and not closer.hidden)
closer:Hide()
assert(drawer.hidden, "Escape")
runClick(env, tab)
state.combat = true
closer:Hide()
assert(not drawer.hidden, "in combat it stays open")
state.combat = false
fire("PLAYER_REGEN_ENABLED")
runClick(env, tab)
runClick(env, tab)
assert(not drawer.hidden and not closer.hidden)
-- The mouse away for six seconds closes it; over it, never.
closer.scripts.OnUpdate(closer, 5)
assert(not drawer.hidden)
drawer.mouseOver = true
closer.scripts.OnUpdate(closer, 5)
assert(not drawer.hidden, "hovered")
drawer.mouseOver = false
closer.scripts.OnUpdate(closer, 3)
assert(not drawer.hidden, "the clock starts again once the mouse leaves")
closer.scripts.OnUpdate(closer, 3)
assert(drawer.hidden)
-- Turned off: buttons and the clock leave it open; Escape still closes it.
set("raidTools.autoClose", false)
runClick(env, tab)
ready:Click()
closer.scripts.OnUpdate(closer, 30)
assert(not drawer.hidden)
closer:Hide()
assert(drawer.hidden)
set("raidTools.autoClose", true)
-- It opens clear of group frames beside the tab.
local blockers = { "AuroFramesParty", "AuroFramesRaid", "AuroFramesMainTank", "CompactPartyFrame",
    "CompactRaidFrameContainer", "PartyFrame" }
local saw = {}
for _, name in ipairs(blockers) do
    if env[name] then saw[name] = env[name].hidden; env[name]:Hide() end
end
local party = env.CompactPartyFrame
party.hidden, party.parent = false, env.UIParent
party.left, party.top, party.width, party.height = 4, 480, 120, 200
tab.left, tab.top = 4, 500
frames:AnchorRaidToolsDrawer()
assert(drawer.points[1][4] == 4 + (124 - 60), "past the party frames (rims: 4 apart)")
party.top = 100
frames:AnchorRaidToolsDrawer()
assert(drawer.points[1][4] == 4, "nothing below it: beside the tab")
tab.left, tab.top = nil, nil
for name, wasHidden in pairs(saw) do env[name].hidden = wasHidden end
party.left, party.top, party.width, party.height = nil, nil, 100, 20
frames:AnchorRaidToolsDrawer()

-- A strip: two rows beside the tab, markers over the rest, short labels, no header.
set("raidTools.style", "strip")
assert(drawer.title.hidden and drawer.count.hidden)
assert(drawer.height == 2 * 22 + 2 + 2 * 3, "two rows as tall as a marker")
local unitTab = drawer.unitTab
assert(unitTab.points[1][4] == 3 and unitTab.height == 22)
assert(drawer.targets.points[1][4] == 3 + unitTab.width + 2 + drawer.groundTab.width + 2)
assert(drawer.targets.buttons[5].points[1][5] == 0 and clearTarget.points[1][4] == 8 * (22 + 2), "markers in one row")
assert(drawer.targets.width == 9 * 22 + 8 * 2)
assert(ready.points[1][4] == 3 and ready.points[1][5] == -(3 + 22 + 2), "checks under the markers")
-- Both rows end at the drawer's edge, with or without the instance button.
local function rightEdge(button) return button.points[1][4] + button.width end
assert(rightEdge(drawer.targets) == drawer.width - 3 and rightEdge(leave) == drawer.width - 3)
state.instance, state.combat = true, true
local before = drawer.width
fire("GROUP_ROSTER_UPDATE")
assert(not leaveInstance.hidden and rightEdge(leaveInstance) == drawer.width - 3 and drawer.width == before)
assert(leaveInstance.points[1][4] == rightEdge(leave) + 2, "beside Leave, in combat too")
state.instance, state.combat = false, false
fire("GROUP_ROSTER_UPDATE")
assert(rightEdge(leave) == drawer.width - 3)
assert(everyone.text.text == "Assist" and leave.text.text == "Leave")
local wide = drawer.width
leave:Click()
assert(leave.text.text == "Again?")
state.timers[#state.timers]()
assert(leave.text.text == "Leave")
-- Parts can be left out, in a strip or a block.
set("raidTools.checks", false)
assert(ready.hidden and roles.hidden and pull.hidden and drawer.width < wide)
set("raidTools.world", false)
assert(unitTab.hidden and drawer.groundTab.hidden and not drawer.targets.hidden and drawer.world.hidden)
assert(drawer.targets.points[1][4] == 3, "markers first")
set("raidTools.group", false)
set("raidTools.leave", false)
assert(convert.hidden and everyone.hidden and leave.hidden)
state.instance = true
fire("GROUP_ROSTER_UPDATE")
assert(leaveInstance.hidden, "left out stays out")
state.instance = false
fire("GROUP_ROSTER_UPDATE")
assert(drawer.width == 3 + 9 * 22 + 8 * 2 + 3 and drawer.height == 22 + 2 * 3, "markers only: one row")
set("raidTools.style", "block")
assert(not drawer.title.hidden and drawer.width == 5 * 22 + 4 * 2 + 2 * 6)
local short = drawer.height
for _, key in ipairs({ "checks", "world", "group", "leave" }) do set("raidTools." .. key, true) end
assert(drawer.height > short and not ready.hidden and not unitTab.hidden and not leave.hidden)
assert(everyone.text.text == "All assist" and leave.text.text == "Leave group")

-- Size and panel.
set("raidTools.size", 30)
assert(skull.width == 30 and drawer.targets.buttons[5].points[1][5] == -(30 + 2))
assert(drawer.width == 5 * 30 + 4 * 2 + 2 * 6)
set("raidTools.panel", false)
assert(drawer.panel.hidden)
set("raidTools.panel", true)

-- A tab on the right half opens its drawer to the left.
tab.left = 800
assert(engine.Layout:SetUnlocked(true))
local entry = engine.Layout:GetEntry("AuroFrames:raidTools")
assert(engine.Layout:SetOffset(entry, "x", 30))
assert(tab.side == "LEFT" and drawer.points[1][1] == "TOPRIGHT" and drawer.points[1][3] == "TOPLEFT")
assert(engine.Layout:SetUnlocked(false))
tab.left = nil

-- Blizzard's manager back while kept, or with the tools off.
set("raidTools.hideBlizzard", false)
assert(env.CompactRaidFrameManager:GetParent() == env.UIParent and not tab.hidden)
set("raidTools.hideBlizzard", true)
assert(env.CompactRaidFrameManager:GetParent() == hidden)
set("raidTools.enabled", false)
assert(tab.hidden and tab.drivers.visibility == nil and env.CompactRaidFrameManager:GetParent() == env.UIParent)
assert(not engine.Layout:GetEntry("AuroFrames:raidTools").spec.isActive())
set("raidTools.enabled", true)
assert(not tab.hidden and env.AuroFramesRaidTools == tab and env.CompactRaidFrameManager:GetParent() == hidden)

-- In combat a change waits for combat to end.
state.combat = true
local ok = engine:SetOption("AuroFrames", "raidTools.size", 24)
assert(ok and skull.width == 30)
state.combat = false
engine.events.scripts.OnEvent(engine.events, "PLAYER_REGEN_ENABLED")
assert(skull.width == 24)

-- Repair.
local saved = frames.db
saved.raidTools.size, saved.raidTools.show, saved.raidTools.pull, saved.raidTools.fade = 99, "sometimes", 0, "no"
saved.positions.raidTools, saved.raidTools.style, saved.raidTools.leave = "here", "pile", 1
local fixed = frames:Repair(saved)
assert(saved.raidTools.size == 22 and saved.raidTools.show == "group" and saved.raidTools.pull == 10)
assert(saved.raidTools.style == "block" and saved.raidTools.leave == true)
assert(saved.raidTools.fade == false and saved.positions.raidTools.x == 4 and #fixed == 7)

-- Module off: the tab goes and Blizzard's manager comes back.
assert(engine:SetModuleEnabled("AuroFrames", false))
assert(tab.hidden and env.CompactRaidFrameManager:GetParent() == env.UIParent)
assert(engine:SetModuleEnabled("AuroFrames", true))
assert(not tab.hidden)
assert(#state.errors == 0, tostring(state.errors[1]))

-- A bare client: no snippets, no world markers, no countdown ------------------------------------------

env, state, engine, frames = start(false)
assert(engine:SetModuleEnabled("AuroFrames", true))
tab = env.AuroFramesRaidTools
drawer = tab.drawer
assert(tab.template == nil and not tab.secure and tab.attributes == nil, "a plain tab")
assert(not drawer.world and not drawer.unitTab and not drawer.groundTab, "no Ground grid without world markers")
local labels = {}
for _, each in ipairs(frames:RaidToolsButtons(tab)) do
    if each.text then labels[#labels + 1] = each.text.text end
end
labels = table.concat(labels, "|")
assert(labels:find("Ready", 1, true) and not labels:find("Pull", 1, true), "no Pull without Blizzard's countdown")
-- The plain tab opens out of combat only.
tab:Click()
assert(not drawer.hidden)
state.combat = true
tab:Click()
assert(not drawer.hidden, "in combat it stays as it is")
state.combat = false
tab:Click()
assert(drawer.hidden)
-- The drawer is shorter by the Unit / Ground row.
assert(drawer.targets.points[1][5] == -(6 + 14 + 4))
assert(#state.errors == 0, tostring(state.errors[1]))

print("AuroFrames: raid tools: secure markers and world markers, the secure tab and Unit / Ground switches, "
    .. "plain fallbacks without snippets, ready and role checks, pull, convert, everyone assistant, two-click leave, "
    .. "closing on its own and on Escape, opening clear of group frames, the strip, leaving parts out, "
    .. "permissions, visibility, fading, size, the side it opens to, Blizzard's raid manager, combat deferral, "
    .. "repair and the module turned off passed")

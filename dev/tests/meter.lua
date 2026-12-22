-- M14: AuroMeter. Displays over a mock C_DamageMeter (enum fallbacks and
-- Enum tables), restricted values and tables, sorting, the pinned own bar,
-- scrolling, display and segment switching with past fights, threat (target
-- and target's target, tank mark, warning and status colors), tooltips with
-- spells, the breakdown panel and death recap, reports (parsing, channels,
-- restricted values), visibility rules with the combat linger, unlock and
-- resize, Blizzard's meter hidden through the Cleaner (and given back, in
-- combat only afterwards), commands, repair, profiles and the second window.
--
-- Blizzard's meter frame is guarded: a field written onto it fails the test.
-- Usage: lua dev/tests/meter.lua
local client = dofile("dev/tests/support/client.lua")

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
local secret = setmetatable({}, { __tostring = function() return "secret" end })
local state = {
    combat = false, errors = {}, output = {}, writes = {}, timers = {}, now = 100, sent = {}, tooltip = {},
    locked = {}, available = true, group = false, raid = false, instance = false, guild = true, shift = false,
    calls = {}, resets = 0, recapOpened = nil,
}
env.print = function(message) state.output[#state.output + 1] = tostring(message) end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return state.now end
local function timer(fn, delay)
    local t = { fn = fn, delay = delay }
    function t:Cancel() self.cancelled = true end
    state.timers[#state.timers + 1] = t
    return t
end
env.C_Timer = {
    After = function(delay, fn) timer(fn, delay) end,
    NewTimer = function(delay, fn) return timer(fn, delay) end,
    NewTicker = function(delay, fn) local t = timer(fn, delay); t.ticker = true; return t end,
}
-- Runs due timers; with maxDelay, only those at or below it (the rest wait).
local function runTimers(maxDelay)
    for _ = 1, 50 do
        local due, later = state.timers, {}
        state.timers = {}
        local ran = false
        for _, t in ipairs(due) do
            if t.ticker or t.cancelled or (maxDelay and t.delay > maxDelay) then
                if not t.cancelled then later[#later + 1] = t end
            else
                ran = true
                t.fn()
            end
        end
        for _, t in ipairs(later) do state.timers[#state.timers + 1] = t end
        if not ran then return end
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

-- Group, units and threat ---------------------------------------------------------------------------
-- You (a mage), party1 (a warrior tank) and the target, an ogre; or a
-- friendly target whose target is the ogre.

local units = {
    player = { name = "Test Character", class = "MAGE" },
    party1 = { name = "Tank-OtherRealm", class = "WARRIOR" },
    ogre = { name = "Ogre Brute", enemy = true },
    friend = { name = "Ally Priest", class = "PRIEST" },
}
state.target = "ogre"
state.threat = {
    player = { false, 1, 60, 60, 6000 },
    party1 = { true, 3, 100, 100, 10000 },
}
local function resolve(token)
    if token == "target" then return state.target end
    if token == "targettarget" then return state.target == "friend" and "ogre" or nil end
    if token == "party1" and not state.group then return nil end
    return units[token] and token or nil
end
env.UnitExists = function(token) return resolve(token) ~= nil end
env.UnitCanAttack = function(_, token) local u = units[resolve(token) or ""]; return u ~= nil and u.enemy == true end
env.UnitName = function(token) local u = units[resolve(token) or ""]; return u and u.name end
env.UnitClass = function(token) local u = units[resolve(token) or ""]; return u and u.class, u and u.class end
env.UnitIsUnit = function(a, b) return resolve(a) ~= nil and resolve(a) == resolve(b) end
env.UnitDetailedThreatSituation = function(token, mob)
    if resolve(mob) ~= "ogre" then return nil end
    local row = state.threat[resolve(token) or ""]
    if not row then return nil end
    return row[1], row[2], row[3], row[4], row[5]
end
env.IsInGroup = function() return state.group end
env.IsInRaid = function() return state.raid end
env.IsInInstance = function() return state.instance, state.instance and "party" or "none" end
env.IsInGuild = function() return state.guild end
env.IsShiftKeyDown = function() return state.shift end
env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 },
    PRIEST = { r = 1, g = 1, b = 1 }, ROGUE = { r = 1, g = 0.96, b = 0.41 } }
env.C_AddOns = { IsAddOnLoaded = function() return false end }
env.C_ChatInfo = { SendChatMessage = function(text, chatType, _, target)
    state.sent[#state.sent + 1] = { text = text, chatType = chatType, target = target }
end }
env.AbbreviateNumbers = function(value)
    if value == secret then return secret end
    return tostring(value)
end
env.C_Spell = { GetSpellName = function(id) return ({ [133] = "Fireball", [116] = "Frostbolt", [2136] = "Fire Blast" })[id] end }

-- The client's meter -------------------------------------------------------------------------------------
-- sessions[sessionType][meterType] and history[id][meterType]; sources by guid.

local function source(name, amount, perSecond, class, extra)
    local entry = { name = name, totalAmount = amount, amountPerSecond = perSecond, classFilename = class,
        isLocalPlayer = false, specIconID = 135810, sourceGUID = "Player-" .. name, deathRecapID = 0 }
    for key, value in pairs(extra or {}) do entry[key] = value end
    return entry
end
local function session(sources, total, max)
    if max == nil then
        max = 0
        for _, entry in ipairs(sources) do max = math.max(max, entry.totalAmount) end
    end
    return { combatSources = sources, totalAmount = total, maxAmount = max, durationSeconds = 95 }
end
local damage = session({
    source("Rogue-Realm", 50000, 520, "ROGUE"),
    source("Test Character", 1200000, 12631, "MAGE", { isLocalPlayer = true }),
    source("Tank-OtherRealm", 300000, 3157, "WARRIOR"),
}, 1550000)
state.sessions = { [1] = { [0] = damage, [2] = session({ source("Ally Priest", 800000, 8421, "PRIEST") }, 800000) },
    [0] = { [0] = session({ source("Test Character", 5000000, 9000, "MAGE", { isLocalPlayer = true }) }, 5000000) } }
state.history = {
    [7] = { [0] = session({ source("Test Character", 70000, 700, "MAGE", { isLocalPlayer = true }) }, 70000) },
    [8] = { [0] = session({ source("Tank-OtherRealm", 80000, 800, "WARRIOR") }, 80000) },
}
-- Past sessions without their own duration: the list gives it.
state.history[7][0].durationSeconds, state.history[8][0].durationSeconds = nil, nil
state.historyList = { { sessionID = 7, name = "Hogger", durationSeconds = 40 }, { sessionID = 8, name = "", durationSeconds = 12 } }
state.spells = {
    ["Player-Test Character"] = { totalAmount = 1200000, combatSpells = {
        { spellID = 116, totalAmount = 300000, creatureName = "" },
        { spellID = 133, totalAmount = 700000, creatureName = "" },
        { spellID = 2136, totalAmount = 200000, creatureName = "Water Elemental" },
    } },
}
state.duration = 95
env.C_DamageMeter = {
    IsDamageMeterAvailable = function() return state.available, state.reason end,
    GetCombatSessionFromType = function(sessionType, meterType)
        state.calls[#state.calls + 1] = "type:" .. sessionType .. ":" .. meterType
        return (state.sessions[sessionType] or {})[meterType] or session({}, 0)
    end,
    GetCombatSessionFromID = function(id, meterType)
        state.calls[#state.calls + 1] = "id:" .. id .. ":" .. meterType
        return (state.history[id] or {})[meterType] or session({}, 0)
    end,
    GetAvailableCombatSessions = function() return state.historyList end,
    GetSessionDurationSeconds = function() return state.duration end,
    GetCombatSessionSourceFromType = function(_, _, guid) return state.spells[guid] or { combatSpells = {} } end,
    GetCombatSessionSourceFromID = function(_, _, guid) return state.spells[guid] or { combatSpells = {} } end,
    ResetAllCombatSessions = function() state.resets = state.resets + 1 end,
}
env.C_DeathRecap = {
    GetRecapEvents = function(id)
        if id ~= 41 then return {} end
        return {
            { timestamp = 10, amount = 3000, currentHP = 5000, spellId = 133, sourceName = "Ogre Brute" },
            { timestamp = 12, amount = 6000, overkill = 1000, currentHP = 0, spellName = "Crush", sourceName = "Ogre Brute" },
            { timestamp = 11, amount = secret, currentHP = 2000, spellName = "Hidden" },
            state.lockedEvent,
        }
    end,
    GetRecapMaxHealth = function() return 10000 end,
}
-- A restricted event errors when read, like the client's.
state.lockedEvent = setmetatable({}, { __index = function() error("read a restricted recap event") end })
state.locked[state.lockedEvent] = true
env.OpenDeathRecapUI = function(id) state.recapOpened = id end

local created = client.install(env)
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.LibStub = function(name, silent)
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function(value) return value == secret end,
        CanAccessTable = function(t) return not state.locked[t] end } }
end
client.methods.SetWordWrap = function() end
client.methods.SetFormattedText = function(self, format, ...)
    for i = 1, select("#", ...) do
        if select(i, ...) == secret then self.text = "secret:" .. format; return end
    end
    self.text = string.format(format, ...)
end
local setText = client.methods.SetText
client.methods.SetText = function(self, value)
    if value == secret then self.text = "secret"; return end
    return setText(self, value)
end
local setValue = client.methods.SetValue
client.methods.SetValue = function(self, value)
    if value == secret then self.value = value; return end
    return setValue(self, value)
end
client.methods.SetMinMaxValues = function(self, low, high) self.minValue, self.maxValue = low, high end
client.methods.SetResizeBounds = function(self, ...) self.resizeBounds = { ... } end
local tip = env.GameTooltip
function tip:SetOwner(owner) self.owner = owner; state.tooltip = {} end
function tip:GetOwner() return self.owner end
function tip:SetText(text) state.tooltip[#state.tooltip + 1] = tostring(text) end
function tip:AddLine(text) state.tooltip[#state.tooltip + 1] = tostring(text) end
function tip:AddDoubleLine(left, right) state.tooltip[#state.tooltip + 1] = tostring(left) .. " = " .. tostring(right) end

-- Blizzard's meter, guarded.
local mockFields = { rotation = true, thickness = true, startPoint = true, endPoint = true, parent = true, hidden = true, points = true, events = true, scripts = true, width = true,
    height = true, scale = true, alpha = true, level = true, mouse = true }
local function guard(frame, label)
    local base = getmetatable(frame)
    setmetatable(frame, { __index = base.__index, __newindex = function(t, key, value)
        if not mockFields[key] then state.writes[#state.writes + 1] = label .. "." .. tostring(key) end
        rawset(t, key, value)
    end })
    return frame
end
env.DamageMeter = guard(client.widget("Frame", "DamageMeter", env.UIParent), "DamageMeter")

-- AuroEngine and AuroMeter ---------------------------------------------------------------------------------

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
local engine, meter = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
env.AuroEngine = env.AuroEngine or engine
for _, file in ipairs({ "Data", "Menu", "Window", "Breakdown", "Report", "Core" }) do
    load("AuroMeter/" .. file .. ".lua", "AuroMeter", meter)
end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
runTimers()
local function fire(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end
local function set(key, value)
    local ok, failure = engine:SetOption("AuroMeter", key, value)
    assert(ok, failure)
    runTimers()
end
local function hasOutput(fragment)
    for _, line in ipairs(state.output) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end
local function command(text) env.SlashCmdList.AUROENGINE("meter " .. text) runTimers() end
local function hasTip(fragment)
    for _, line in ipairs(state.tooltip) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end
local function rowText(i, side) return meter.rows[i][side or "left"].text end
local function shownRows()
    local count = 0
    for _, row in ipairs(meter.rows) do
        if row:IsShown() then count = count + 1 end
    end
    return count
end
local function refresh() meter:Refresh() end
local function noWrites(where)
    assert(#state.writes == 0, where .. ": AuroMeter wrote to Blizzard's meter: " .. table.concat(state.writes, ", "))
end
local hidden = engine.Cleaner.hiddenParent

-- Off by default ------------------------------------------------------------------------------------------

assert(engine.modules.AuroMeter and engine.modules.AuroMeter.status == "ready", "AuroMeter registered")
assert(not engine:IsModuleEnabled("AuroMeter"), "off by default")
assert(meter.frame == nil and env.DamageMeter.parent == env.UIParent, "nothing made or hidden while off")
assert(engine.Layout:GetEntry("AuroMeter:window"), "the layout editor knows the meter")
command("report")
assert(hasOutput("turn AuroMeter on first"), "commands wait for the module")

-- On: the window, Blizzard's meter parked ------------------------------------------------------------------

assert(engine:SetModuleEnabled("AuroMeter", true))
runTimers()
assert(meter.active and meter.frame:IsShown(), "the meter shows")
local selfTest = dofile("dev/tests/support/selftest.lua")
assert(selfTest(engine, "AuroMeter") == "pass The client's meter data is available.", selfTest(engine, "AuroMeter"))
assert(env.DamageMeter.parent == hidden, "Blizzard's meter is parked")
assert(not ticking(), "no per-second refresh out of combat")
assert(engine.Cleaner:IsHidden("DamageMeter"))
noWrites("on")

-- MTR-01: damage, sorted, ranked, per second, realms stripped.
assert(meter.title.text == "Damage done", "the display's name")
assert(meter.segment.text.text == "Current  1:35", "segment and duration: " .. tostring(meter.segment.text.text))
assert(meter.segment.width >= #"Current  1:35" * 6, "the segment fits its text")
assert(shownRows() == 3, "three sources")
assert(rowText(1) == "1. Test Character" and rowText(2) == "2. Tank" and rowText(3) == "3. Rogue",
    "sorted by amount, realms stripped: " .. tostring(rowText(2)))
assert(rowText(1, "right") == "1.2M (12.6K)", "total and per second: " .. tostring(rowText(1, "right")))
assert(rowText(3, "right") == "50K (520)")
assert(meter.rows[1].maxValue == 1200000 and meter.rows[1].value == 1200000, "bars against the session maximum")
assert(meter.rows[1].mark:IsShown() and not meter.rows[2].mark:IsShown(), "your own bar is marked")
assert(meter.rows[1].icon:IsShown(), "specialization icons")
assert(state.calls[#state.calls] == "type:1:0", "current session, damage done, from the enum fallbacks")

set("showPercent", true)
assert(rowText(1, "right") == "1.2M (12.6K, 77.4%)", "share of the total: " .. tostring(rowText(1, "right")))
set("perSecond", false)
assert(rowText(1, "right") == "1.2M (77.4%)")
set("showPercent", false)
set("perSecond", true)
set("showRank", false)
assert(rowText(1) == "Test Character", "rank numbers off")
set("showRank", true)
set("showIcons", false)
assert(not meter.rows[1].icon:IsShown(), "icons off")
set("showIcons", true)

-- Enum tables win over the fallbacks.
env.Enum = { DamageMeterType = { DamageDone = 40 }, DamageMeterSessionType = { Current = 41 } }
refresh()
assert(state.calls[#state.calls] == "type:41:40", "the client's enum values")
env.Enum = nil

-- Restricted values: handed over untouched, client order kept.
local restricted = session({
    source("Rogue-Realm", secret, secret, "ROGUE"),
    source("Test Character", secret, secret, "MAGE", { isLocalPlayer = true, name = secret }),
}, secret, secret)
state.sessions[1][0] = restricted
refresh()
assert(#state.errors == 0, "no errors on restricted values: " .. tostring(state.errors[1]))
assert(meter.rows[1].value == secret and meter.rows[1].maxValue == secret, "restricted bars")
assert(rowText(1, "right") == "secret:%s (%.0f)", "restricted values formatted by the client")
assert(rowText(1) == "1. Rogue" and rowText(2) == "secret:%s%s", "client order kept; restricted names")
meter:FillTooltip(tip, meter.rows[1].entry)
assert(hasTip("restricted in combat"), "the tooltip says values are restricted")
state.locked[restricted] = true
refresh()
assert(meter.empty.text == "Meter data is restricted right now." and shownRows() == 0, "a restricted session")
state.locked[restricted] = nil
state.sessions[1][0] = damage
state.available, state.reason = false, "Not in this zone."
refresh()
assert(meter.empty.text == "Not in this zone.", "the client's reason when the meter is unavailable")
state.available, state.reason = true, nil
local available = env.C_DamageMeter.IsDamageMeterAvailable
env.C_DamageMeter.IsDamageMeterAvailable = function() error("boom") end
refresh()
assert(meter.empty.text == "Could not check the damage meter." and #state.errors == 0, "a failing check")
env.C_DamageMeter.IsDamageMeterAvailable = available
refresh()
assert(meter.empty.text == "" and shownRows() == 3)

-- MTR-04: tooltips with spells; the pinned own bar; scrolling.
meter:FillTooltip(tip, meter.rows[1].entry)
assert(hasTip("Rank = 1") and hasTip("Per second = 12.6K") and hasTip("Fireball = 700K (58%)")
    and hasTip("Fire Blast (Water Elemental) = 200K (17%)"), "spells in the tooltip: " .. table.concat(state.tooltip, "|"))
set("rows", 1)
damage.combatSources[2].isLocalPlayer = false
damage.combatSources[1].isLocalPlayer = true
refresh()
assert(rowText(1) == "3. Rogue", "your bar takes the last row when out of view: " .. tostring(rowText(1)))
set("pinPlayer", false)
assert(rowText(1) == "1. Test Character")
meter:Scroll(1)
assert(rowText(1) == "2. Tank", "the wheel scrolls")
meter:Scroll(5)
assert(rowText(1) == "3. Rogue" and meter.offset == 2, "stops at the end")
meter:Scroll(-9)
assert(meter.offset == 0)
set("pinPlayer", true)
set("rows", 10)
damage.combatSources[1].isLocalPlayer = false
damage.combatSources[2].isLocalPlayer = true

-- Display switching (MTR-01) -----------------------------------------------------------------------------

meter.header.scripts.OnClick(meter.header, "LeftButton")
assert(engine:GetOption("AuroMeter", "mode") == "healing" and meter.title.text == "Healing done", "click: next display")
meter.header.scripts.OnClick(meter.header, "RightButton")
assert(meter.db.mode == "damage", "right-click: back")
meter.header.scripts.OnMouseWheel(meter.header, -1)
assert(meter.db.mode == "healing")
meter.header.scripts.OnMouseWheel(meter.header, 1)
assert(meter.db.mode == "damage")
meter.header.scripts.OnClick(meter.header, "RightButton")
assert(meter.db.mode == "threat", "wraps round to the last display")
meter.header.scripts.OnClick(meter.header, "LeftButton")
command("mode heal")
assert(meter.db.mode == "healing" and hasOutput("display: Healing done"), "a display by prefix")
command("mode avoid")
assert(meter.db.mode == "avoidable" and state.calls[#state.calls] == "type:1:8", "avoidable damage")
command("mode deaths")
assert(state.calls[#state.calls] == "type:1:9", "deaths: the documented value")
command("mode enemy damage")
assert(meter.db.mode == "enemies" and state.calls[#state.calls] == "type:1:10", "enemy damage taken, by label")
command("mode nonsense")
assert(hasOutput("unknown display: nonsense"))
command("mode damage")

-- Segments (MTR-03) ----------------------------------------------------------------------------------------

meter.segment.scripts.OnClick(meter.segment, "LeftButton")
assert(meter.db.segment == "overall" and meter.segment.text.text:find("^Overall") and rowText(1, "right") == "5M (9K)",
    "overall")
meter.segment.scripts.OnClick(meter.segment, "LeftButton")
assert(meter.history and meter.history.id == 8 and meter.segment.text.text == "Fight 8  0:12",
    "past fights, newest first: " .. tostring(meter.segment.text.text))
assert(state.calls[#state.calls] == "id:8:0")
meter.segment.scripts.OnMouseWheel(meter.segment, -1)
assert(meter.history.id == 7 and meter.segment.text.text == "Hogger  0:40", "a fight's name")
meter:FillTooltip(tip, meter.rows[1].entry)
assert(hasTip("Fireball"), "spells from a past fight")
meter.segment.scripts.OnClick(meter.segment, "LeftButton")
assert(meter.history == nil and meter.db.segment == "current", "round to current")
meter.segment.scripts.OnClick(meter.segment, "RightButton")
assert(meter.history.id == 7, "right-click goes back")
local lockedList = { { sessionID = 9 } }
state.locked[lockedList] = true
local list = state.historyList
state.historyList = lockedList
refresh()
assert(meter.history and meter.history.id == 7, "a restricted fight list keeps the browsed fight")
state.historyList = list
state.historyList = { { sessionID = 8, name = "", durationSeconds = 12 } }
refresh()
assert(meter.history == nil and meter.segment.text.text:find("^Current"), "a fight that is gone falls back")
command("segment")
assert(meter.db.segment == "overall" and hasOutput("segment: Overall"), "segment with no argument toggles")
command("segment current")
command("segment older")
assert(meter.db.segment == "overall")
command("segment sideways")
assert(hasOutput("unknown segment: sideways"))
command("segment current")
meter:StepSegment(2)
assert(meter.history and meter.history.id == 8)
fire("DAMAGE_METER_RESET")
runTimers()
assert(meter.history == nil and meter.offset == 0, "a reset clears the browsed fight")
command("reset")
assert(state.resets == 1 and hasOutput("meter data reset"), "reset")

-- Threat (MTR-02) ------------------------------------------------------------------------------------------

command("mode threat")
assert(meter.segment.text.text == "Ogre Brute", "the mob's name")
assert(shownRows() == 1 and rowText(1, "right") == "60%", "solo: you only")
state.group = true
fire("GROUP_ROSTER_UPDATE")
runTimers()
assert(shownRows() == 2 and rowText(1) == "1. Tank" and rowText(1, "right") == "100%", "the tank first")
assert(meter.rows[1].mark:IsShown() and meter.rows[1].mark.colorTexture, "the tank is marked")
assert(not meter.rows[2].warning, "60% is below the warning")
state.threat.player[3] = 95
fire("UNIT_THREAT_LIST_UPDATE", "target")
runTimers()
assert(rowText(2, "right") == "95%" and meter.rows[2].warning, "red at the warning share")
set("threatWarning", 0)
assert(not meter.rows[2].warning, "0 turns the warning off")
set("threatWarning", 90)
state.threat.player[1] = true
refresh()
assert(not meter.rows[1].warning and not meter.rows[2].warning, "no warning while you tank")
state.threat.player[1] = false
meter:FillTooltip(tip, meter.rows[1].entry)
assert(hasTip("Has aggro") and hasTip("Threat value = 100"), "threat tooltip")
state.target = "friend"
fire("PLAYER_TARGET_CHANGED")
runTimers()
assert(meter.segment.text.text == "Ogre Brute" and shownRows() == 2, "the friendly target's target")
state.target = nil
refresh()
assert(meter.empty.text == "Target an enemy to see threat." and shownRows() == 0)
state.target = "ogre"
state.threat.player[2] = secret
refresh()
assert(#state.errors == 0, "a restricted status is ignored")
state.threat.player[2] = 1
meter.segment.scripts.OnClick(meter.segment, "LeftButton")
assert(meter.db.segment == "current", "no segments in the threat display")
command("mode damage")
state.group = false

-- Breakdown and death recap (MTR-04) ----------------------------------------------------------------------

meter.rows[1].scripts.OnMouseUp(meter.rows[1], "LeftButton")
local panel = meter.breakdown
assert(panel and panel:IsShown() and panel.count == 3 and panel.title.text == "Test Character", "spells for a bar")
assert(panel.rows[1].left.text == "Fireball" and panel.rows[1].right.text == "700K (58.3%)",
    "largest first with shares: " .. tostring(panel.rows[1].right.text))
assert(not panel.native:IsShown())
meter.rows[2].scripts.OnMouseUp(meter.rows[2], "LeftButton")
assert(panel:IsShown() and panel.count == 0 and panel.noteText == "No spells recorded for this selection.",
    "another bar switches the panel")
meter.rows[1].scripts.OnMouseUp(meter.rows[1], "LeftButton")
meter.rows[1].scripts.OnMouseUp(meter.rows[1], "LeftButton")
assert(not panel:IsShown(), "the same bar again closes it")
state.spells["Player-Test Character"].combatSpells[2].totalAmount = secret
meter.rows[1].scripts.OnMouseUp(meter.rows[1], "LeftButton")
assert(panel.count == 2 and panel.noteText == "Some spells are restricted in combat.", "restricted spells left out")
state.spells["Player-Test Character"].combatSpells[2].totalAmount = 700000
meter:HideBreakdown()
-- In combat a source can have no readable GUID: the panel says so, and the same row closes it.
damage.combatSources[2].sourceGUID = secret
damage.combatSources[2].specIconID = secret
refresh()
assert(meter.rows[1].icon:IsShown() and meter.rows[1].icon.texture == secret, "a restricted icon is drawn")
meter.rows[1].scripts.OnMouseUp(meter.rows[1], "LeftButton")
assert(panel:IsShown() and panel.noteText == "Spell details are restricted in combat and appear afterwards.",
    "no readable source: restricted")
meter.rows[2].scripts.OnMouseUp(meter.rows[2], "LeftButton")
assert(panel:IsShown() and panel.title.text == "Tank", "another row switches")
meter.rows[1].scripts.OnMouseUp(meter.rows[1], "LeftButton")
assert(panel:IsShown() and panel.title.text == "Test Character", "and back")
meter.rows[1].scripts.OnMouseUp(meter.rows[1], "LeftButton")
assert(not panel:IsShown(), "the same row closes it")
damage.combatSources[2].sourceGUID = "Player-Test Character"
damage.combatSources[2].specIconID = 135810
refresh()
command("mode threat")
assert(not panel:IsShown(), "the threat display has no breakdown")

state.sessions[1][9] = session({ source("Test Character", 1, 0, "MAGE", { deathRecapID = 41, isLocalPlayer = true }),
    source("Tank-OtherRealm", 1, 0, "WARRIOR", { deathRecapID = 0 }) }, 2)
command("mode deaths")
meter.rows[1].scripts.OnMouseUp(meter.rows[1], "LeftButton")
assert(panel:IsShown() and panel.count == 2 and panel.title.text == "Test Character: death recap", "a recap")
assert(panel.rows[1].left.text == "-0.0s Crush (Ogre Brute)" and panel.rows[1].right.text == "6K (1K over)",
    "the killing blow on top: " .. tostring(panel.rows[1].left.text) .. " " .. tostring(panel.rows[1].right.text))
assert(panel.rows[2].left.text == "-2.0s Fireball (Ogre Brute)" and panel.rows[2].value == 0.5, "health after each")
assert(panel.noteText == "Some hits are restricted and left out.")
assert(panel.native:IsShown(), "Blizzard's recap is offered")
panel.native.scripts.OnClick(panel.native, "LeftButton")
assert(state.recapOpened == 41, "Blizzard's recap opens")
meter.rows[2].scripts.OnMouseUp(meter.rows[2], "LeftButton")
assert(panel.noteText == "No recap was recorded for this death." and not panel.native:IsShown(),
    "a death without a recap")
command("mode damage")
meter:HideBreakdown()

-- Reports (MTR-06) -----------------------------------------------------------------------------------------

state.output = {}
command("report")
assert(#state.sent == 0 and hasOutput("AuroMeter: Damage done (Current, 1:35)") and hasOutput("1. Test Character 1.2M (12.6K)"),
    "solo, auto prints for you only")
command("report 2 say")
assert(#state.sent == 3 and state.sent[1].chatType == "SAY" and state.sent[3].text == "2. Tank 300K (3.2K)",
    "a count and a channel: " .. tostring(state.sent[3] and state.sent[3].text))
state.sent = {}
command('report whisper "Some Name" 1')
assert(#state.sent == 2 and state.sent[1].chatType == "WHISPER" and state.sent[1].target == "Some Name",
    "a quoted whisper name")
state.sent = {}
command("report party")
assert(#state.sent == 0 and hasOutput("You are not in a group."))
state.group = true
command("report")
assert(state.sent[1].chatType == "PARTY", "auto uses the group")
state.sent = {}
command("report raid")
assert(#state.sent == 0 and hasOutput("You are not in a raid."), "raid needs a raid")
command("report instance")
assert(#state.sent == 0 and hasOutput("You are not in an instance group."), "instance needs an instance group")
state.raid = true
state.sent = {}
command("report")
assert(state.sent[1].chatType == "RAID")
state.sent = {}
command("report party")
assert(#state.sent == 0 and hasOutput("report to raid"), "party chat is not open in a raid")
state.group, state.raid, state.sent = false, false, {}
state.guild = false
command("report guild")
assert(#state.sent == 0 and hasOutput("You are not in a guild."))
state.guild = true
for _, bad in ipairs({ { '"Name', "Close the quoted" }, { "say party", "Give one report channel" },
    { "1 2", "Give the report count once" }, { "whisper", "Name a player" }, { '"Name" say', "must follow whisper" },
    { "yell", "Unknown report channel: yell" } }) do
    state.output = {}
    command("report " .. bad[1])
    assert(hasOutput(bad[2]) and #state.sent == 0, "report " .. bad[1])
end
command("report 99 say")
assert(#state.sent == 4, "at most the sources there are")
assert(meter.ParseReport("500") == 500)
state.sent = {}
state.sessions[1][0] = restricted
command("report say")
assert(#state.sent == 0 and hasOutput("report again after combat"), "restricted values are not reported")
state.sessions[1][0] = damage
state.shift = true
meter.header.scripts.OnClick(meter.header, "LeftButton")
assert(meter.db.mode == "damage" and hasOutput("1. Test Character"), "shift-click reports")
state.shift = false
set("reportChannel", "say")
state.sent = {}
command("report 1")
assert(#state.sent == 2 and state.sent[1].chatType == "SAY", "the saved channel")
set("reportChannel", "auto")

-- Visibility (MTR-05) --------------------------------------------------------------------------------------

set("visibility", "combat")
assert(not meter.frame:IsShown(), "in combat only")
state.combat = true
fire("PLAYER_REGEN_DISABLED")
assert(meter.frame:IsShown() and ticking(), "shows in combat and refreshes every second")
local calls = #state.calls
tick()
assert(#state.calls > calls, "the combat tick refreshes")
state.combat = false
fire("PLAYER_REGEN_ENABLED")
runTimers(1)
assert(meter.frame:IsShown(), "stays up a few seconds after combat")
fire("GROUP_ROSTER_UPDATE")
runTimers(1)
assert(meter.frame:IsShown(), "still up while it lingers")
-- Combat again before the linger ends: the first linger's timer is stale.
local firstLinger = state.timers[#state.timers]
assert(firstLinger.delay == 8)
state.timers[#state.timers] = nil
state.combat = true
fire("PLAYER_REGEN_DISABLED")
state.combat = false
fire("PLAYER_REGEN_ENABLED")
runTimers(1)
firstLinger.fn()
assert(meter.frame:IsShown(), "a stale linger does not hide the meter")
runTimers()
assert(not meter.frame:IsShown(), "then hides")
tick()
assert(not ticking(), "the tick stops out of combat")
set("visibility", "group")
assert(not meter.frame:IsShown())
state.group = true
fire("GROUP_ROSTER_UPDATE")
assert(meter.frame:IsShown(), "in a group")
state.group = false
set("visibility", "instance")
assert(not meter.frame:IsShown())
state.instance = true
fire("ZONE_CHANGED_NEW_AREA")
assert(meter.frame:IsShown(), "in an instance")
state.instance = false
set("visibility", "always")
assert(meter.frame:IsShown())
command("toggle")
assert(not meter.frame:IsShown() and hasOutput("hidden until you show it again"), "toggle hides")
assert(engine.modules.AuroMeter.options.controls[1].label() == "Show meter")
engine.modules.AuroMeter.options.controls[1].action()
assert(meter.frame:IsShown(), "and shows")

-- Unlock, move and resize.
assert(not meter.grip:IsShown())
command("unlock")
assert(meter.grip:IsShown() and meter.unlocked, "unlocked: the grip shows")
command("toggle")
assert(meter.frame:IsShown(), "an unlocked meter stays shown")
command("toggle")
meter.frame.centerX, meter.frame.centerY = 260, 400
meter.header.scripts.OnDragStart(meter.header)
assert(meter.frame.moving, "the header drags while unlocked")
meter.header.scripts.OnDragStop(meter.header)
local position = meter.db.position
assert(position.point == "TOPLEFT" and position.x ~= 4, "the new spot is saved: " .. tostring(position.x))
meter.frame.width, meter.frame.height = 251, 20 + 5 * 13 + 1
meter:FinishSizing()
assert(meter.db.width == 251 and meter.db.rows == 5, "resized: width and bars " .. meter.db.rows)
command("lock")
assert(not meter.grip:IsShown())
meter.header.scripts.OnDragStart(meter.header)
assert(not meter.frame.moving or meter.frame.moving == false, "locked: no drag")
command("position")
assert(meter.db.position.x == 4 and meter.db.position.y == -4, "position reset")
-- Modern: the top left corner, where Blizzard's own meter sits; Classic: the left edge
-- under the party, as the player frame holds the corner. Reset keeps the layout.
assert(engine.Layout:ApplyLayout("modern"))
assert(meter.db.position.point == "TOPLEFT" and meter.db.position.x == 5 and meter.db.position.y == -5)
meter.db.position.x = 300
command("position")
assert(meter.db.position.x == 5 and meter.db.position.y == -5, "reset to the active layout's spot")
assert(engine.Layout:ApplyLayout("classic"))
assert(meter.db.position.x == 4 and meter.db.position.y == -605, "Classic: under the party")
assert(engine.Layout:ApplyLayout("aurochs") and meter.db.position.y == -4)
set("rows", 10)
set("width", 300)
set("backgroundAlpha", 0.3)
assert(meter.frame.width == 300 and meter.frame.height == 20 + 10 * 13 + 1, "size from the settings")

-- Blizzard's meter ----------------------------------------------------------------------------------------

set("hideBlizzard", false)
assert(env.DamageMeter.parent == env.UIParent, "given back when the setting is off")
state.combat = true
set("hideBlizzard", true)
assert(env.DamageMeter.parent == env.UIParent, "waits for combat")
state.combat = false
fire("PLAYER_REGEN_ENABLED")
runTimers()
assert(env.DamageMeter.parent == hidden, "parked after combat")
noWrites("Blizzard's meter")

-- Repair and profiles --------------------------------------------------------------------------------------

local saved = { rows = 0, width = "wide", barHeight = 12.5, mode = "nope", segment = 3, visibility = "never",
    reportChannel = "yell", backgroundAlpha = 2, showRank = "yes", position = { x = "left" } }
local fixed = meter:Repair(saved)
local fixedSet = {}
for _, key in ipairs(fixed) do fixedSet[key] = true end
for _, key in ipairs({ "rows", "width", "barHeight", "mode", "segment", "visibility", "reportChannel",
    "backgroundAlpha", "showRank", "position", "fontSize", "hideBlizzard" }) do
    assert(fixedSet[key], "repair restores " .. key)
end
assert(saved.rows == 5 and saved.width == 380 and saved.barHeight == 12 and saved.mode == "damage"
    and saved.segment == "current" and saved.visibility == "always" and saved.reportChannel == "auto"
    and saved.backgroundAlpha == 0.6 and saved.showRank == true and saved.position.y == -4,
    "repair restores damaged settings")
local good = { mode = "threat", segment = "overall", visibility = "combat", reportChannel = "guild", backgroundAlpha = 0 }
meter:Repair(good)
assert(good.mode == "threat" and good.segment == "overall" and good.visibility == "combat"
    and good.reportChannel == "guild" and good.backgroundAlpha == 0, "repair keeps good values")

set("mode", "healing")
assert(engine:CreateProfile("Second"))
assert(engine:SetProfile("Second"))
runTimers()
assert(not meter.active and not meter.frame:IsShown() and env.DamageMeter.parent == env.UIParent,
    "a new profile has the meter off and Blizzard's back")
assert(engine:SetModuleEnabled("AuroMeter", true))
runTimers()
assert(meter.db.mode == "damage" and meter.title.text == "Damage done", "the new profile's settings")
assert(engine:SetProfile("Default"))
runTimers()
assert(meter.active and meter.db.mode == "healing" and meter.title.text == "Healing done", "back to the first profile")

-- The second window (MTR-01) --------------------------------------------------------------------------------
-- A second instance of the window: its own display, segment, spot and rows,
-- the meter's look and visibility.

local second, db = meter.second, meter.db
local secondEntry = engine.Layout:GetEntry("AuroMeter:second")
assert(secondEntry and not secondEntry.spec.isActive(), "the layout editor knows the second window")
assert(db.second == false and second.frame == nil, "off by default, nothing built")
assert(not engine:SetOption("AuroMeter", "secondMode", "damage"), "its display waits for it to be on")
set("mode", "damage")
set("second", true)
assert(second.frame and second.frame ~= meter.frame and second.frame:IsShown() and secondEntry.spec.isActive(),
    "turned on, a second window shows")
assert(second.title.text == "Healing done" and meter.title.text == "Damage done", "its own display: Healing")
assert(second.rows[1].left.text == "1. Ally Priest" and rowText(1) == "1. Test Character", "its own bars")
assert(second.frame.width == meter.frame.width and second.frame.height == meter.frame.height and not second.grip,
    "the meter's size, no grip of its own")
second.header.scripts.OnClick(second.header, "LeftButton")
assert(db.secondMode ~= "healing" and db.mode == "damage" and meter.title.text == "Damage done",
    "its header changes only its display")
set("secondMode", "healing")
assert(second.title.text == "Healing done")
second.segment.scripts.OnClick(second.segment, "LeftButton")
assert(db.secondSegment == "overall" and db.segment == "current" and second.segment.text.text:find("^Overall"),
    "its own segment: " .. tostring(second.segment.text.text))
second.segment.scripts.OnClick(second.segment, "LeftButton")
assert(second.history and second.history.id == 8 and meter.history == nil, "its own past fight")
set("secondSegment", "current")
assert(second.history == nil and second.segment.text.text:find("^Current"), "back to the current fight")

-- The breakdown belongs to the window that opened it.
second.rows[1].scripts.OnMouseUp(second.rows[1], "LeftButton")
assert(meter.breakdown:IsShown() and meter.breakdownOwner == second and panel.mode == "healing",
    "a second-window bar opens the breakdown for its display")
meter:Refresh()
meter:SetMode("threat")
assert(meter.breakdown:IsShown() and panel.mode == "healing", "the meter's changes leave it alone")
meter:SetMode("damage")
second:SetMode("threat")
assert(not meter.breakdown:IsShown() and not meter.breakdownOwner, "its own threat display closes it")
second:SetMode("healing")

-- Reports: shift-click reports its display.
state.output, state.shift = {}, true
second.header.scripts.OnClick(second.header, "LeftButton")
state.shift = false
assert(hasOutput("AuroMeter: Healing done (Current, 1:35)") and hasOutput("1. Ally Priest"), "shift-click reports it")

-- Restricted values: handed over untouched, as in the meter.
state.sessions[1][2] = restricted
second:Refresh()
assert(#state.errors == 0, "no errors on restricted values: " .. tostring(state.errors[1]))
assert(second.rows[1].value == secret and second.rows[1].right.text == "secret:%s (%.0f)", "restricted bars")
state.sessions[1][2] = session({ source("Ally Priest", 800000, 8421, "PRIEST") }, 800000)
second:Refresh()

-- Visibility follows the meter.
set("visibility", "combat")
assert(not meter.frame:IsShown() and not second.frame:IsShown(), "both wait for combat")
state.combat = true
fire("PLAYER_REGEN_DISABLED")
assert(meter.frame:IsShown() and second.frame:IsShown(), "both show in combat")
calls = #state.calls
tick()
assert(#state.calls >= calls + 2, "both tick in combat")
state.combat = false
fire("PLAYER_REGEN_ENABLED")
runTimers()
assert(not meter.frame:IsShown() and not second.frame:IsShown(), "both hide after the linger")
set("visibility", "always")
assert(second.frame:IsShown())
command("toggle")
assert(not meter.frame:IsShown() and not second.frame:IsShown(), "toggle hides both")
command("toggle")
assert(meter.frame:IsShown() and second.frame:IsShown(), "and shows both")

-- Its own spot: dragged while unlocked, placed by each layout clear of the meter.
command("unlock")
second.frame.centerX, second.frame.centerY = 500, 300
local mainX = db.position.x
second.header.scripts.OnDragStart(second.header)
assert(second.frame.moving, "its header drags while unlocked")
second.header.scripts.OnDragStop(second.header)
assert(db.secondPosition.x ~= 4 and db.position.x == mainX, "its spot is saved apart from the meter's")
command("lock")
command("position")
assert(db.secondPosition.x == 4 and db.secondPosition.y == -94, "position resets it too")
local function clear(a, b)
    local w, h = meter.defaults.width, meter.WindowHeight(meter.defaults)
    return a.x + w <= b.x or b.x + w <= a.x or a.y - h >= b.y or b.y - h >= a.y
end
for name, spot in pairs({ aurochs = { 4, -94 }, classic = { 388, -605 }, modern = { 5, -95 } }) do
    assert(engine.Layout:ApplyLayout(name))
    assert(db.secondPosition.x == spot[1] and db.secondPosition.y == spot[2], name .. ": its spot")
    assert(clear(db.position, db.secondPosition), name .. ": clear of the meter at the default size")
end
assert(engine.Layout:ApplyLayout("aurochs"))

-- Repair, the command, and off.
local damaged = { second = "yes", secondMode = "nope", secondSegment = 3, secondPosition = { x = "left" } }
meter:Repair(damaged)
assert(damaged.second == false and damaged.secondMode == "healing" and damaged.secondSegment == "current"
    and damaged.secondPosition.y == -94, "repair restores the second window's settings")
command("second")
assert(db.second == false and not second.frame:IsShown() and not secondEntry.spec.isActive()
    and hasOutput("second window off"), "/auro meter second turns it off")
command("second")
assert(db.second == true and second.frame:IsShown(), "and on")
second.rows[1].scripts.OnMouseUp(second.rows[1], "LeftButton")
set("second", false)
assert(not second.frame:IsShown() and not meter.breakdown:IsShown(), "off: hidden, its breakdown closed")
assert(meter.frame:IsShown() and meter.title.text == "Damage done", "the meter carries on")

-- The header's menu ------------------------------------------------------------------------------------------

local function menuNode(text, get, run)
    local node = { text = text, get = get, run = run, items = {} }
    local function add(_, ...)
        local child = menuNode(...)
        node.items[#node.items + 1] = child
        return child
    end
    node.CreateTitle, node.CreateButton = add, function(_, label, fn) return add(nil, label, nil, fn) end
    node.CreateRadio, node.CreateCheckbox = add, add
    node.CreateDivider = function() end
    node.SetScrollMode = function(_, height) node.scroll = height end
    return node
end
local function openMenu(window)
    local root = menuNode()
    env.MenuUtil = { CreateContextMenu = function(owner, generator)
        assert(owner == window.menuButton, "the menu belongs to its button")
        generator(owner, root)
    end }
    window.menuButton.scripts.OnClick(window.menuButton, "LeftButton")
    return root
end
local function item(node, text)
    for _, child in ipairs(node.items) do
        if child.text == text then return child end
    end
end
set("second", true)
meter:SetMode("damage")
meter:SetSegment("current")
second:SetMode("healing")
state.historyList = list
local root = openMenu(meter)
local displays, segments = item(root, "Display"), item(root, "Segment")
assert(#displays.items == #meter:AvailableModes(), "every display")
assert(item(displays, "Damage done").get() and not item(displays, "Deaths").get(), "the shown display is marked")
item(displays, "Deaths").run()
assert(meter.db.mode == "deaths" and second:Mode().id == "healing", "the menu changes its own window")
assert(item(displays, "Deaths").get(), "and marks the new one")
assert(item(segments, "Current").get() and segments.scroll, "the segment is marked; a long list scrolls")
item(segments, "Hogger  0:40").run()
assert(meter.history.id == 7 and item(segments, "Hogger  0:40").get() and not item(segments, "Current").get(),
    "a past fight")
assert(item(segments, "Fight 8  0:12"), "a fight without a name")
item(segments, "Overall").run()
assert(not meter.history and meter.db.segment == "overall")
meter:SetSegment("current")
item(displays, "Threat").run()
assert(not item(openMenu(meter), "Segment"), "threat has no segments")
item(displays, "Damage done").run()
state.output = {}
item(openMenu(second), "Report").run()
assert(hasOutput("AuroMeter: Healing done"), "the second window's menu reports its display")
item(root, "Unlock to move and resize").run()
assert(meter.unlocked and item(root, "Unlock to move and resize").get(), "unlock")
item(root, "Unlock to move and resize").run()
assert(not meter.unlocked, "and lock")
item(root, "Second window").run()
assert(db.second == false and not item(root, "Second window").get(), "the second window off")
item(root, "Hide meter").run()
assert(not meter.frame:IsShown(), "hide")
command("toggle")
local resets, realConfirm, accept = state.resets, engine.UI.Confirm, nil
engine.UI.Confirm = function(_, _, _, onAccept) accept = onAccept end
item(root, "Reset meter data").run()
assert(accept and state.resets == resets, "reset asks first")
accept()
runTimers()
assert(state.resets == resets + 1, "then resets")
engine.UI.Confirm = realConfirm
local opened, realSelect, realToggle = nil, engine.SelectOptionsPage, engine.ToggleOptions
engine.SelectOptionsPage = function(_, name) opened = name end
engine.ToggleOptions = function(_, open) assert(open == true) end
item(root, "Settings").run()
assert(opened == "AuroMeter", "settings")
opened, env.MenuUtil = nil, nil
meter.menuButton.scripts.OnClick(meter.menuButton, "LeftButton")
assert(opened == "AuroMeter", "without the client's menus: settings")
engine.SelectOptionsPage, engine.ToggleOptions = realSelect, realToggle

-- Off -------------------------------------------------------------------------------------------------------

command("disable")
runTimers()
assert(not meter.active and not meter.frame:IsShown() and env.DamageMeter.parent == env.UIParent, "off gives everything back")
assert(not ticking(), "no tickers while off")
local before = #state.calls
fire("DAMAGE_METER_CURRENT_SESSION_UPDATED")
runTimers()
assert(#state.calls == before, "no meter reads while off")
command("enable")
runTimers()
assert(meter.active and meter.frame:IsShown() and env.DamageMeter.parent == hidden, "on again")
noWrites("end")
assert(#state.errors == 0, "no errors: " .. tostring(state.errors[1]))

print("AuroMeter: displays, restricted values, segments, threat, breakdown, recap, reports, visibility, "
    .. "moving, Blizzard's meter, repair, profiles and the second window passed")

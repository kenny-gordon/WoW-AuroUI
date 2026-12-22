-- M17: AuroFishing. The readiness rules; single and double clicks setting and
-- clearing AuroFishing's own override binding; combat, moving and casting
-- clearing it; lures by strategy; auto-loot with and without a pole; pause,
-- resume and status; repair; gear swaps; louder splashes; the catch log; and
-- turning the module off.
-- Usage: lua dev/tests/fishing.lua
local client = dofile("dev/tests/support/client.lua")

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
local secret = setmetatable({}, { __tostring = function() return "secret" end })
local state = {
    combat = false, errors = {}, output = {}, timers = {}, now = 100,
    mainHand = 6256, speed = 0, channel = nil, mouseover = false, focus = nil,
    skill = 50, maxSkill = 150, enchant = false, counts = {}, bindings = {}, looted = {}, loot = 0,
}
env.print = function(message) state.output[#state.output + 1] = tostring(message) end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return state.now end
env.time = function() return state.now end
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
-- Runs the timers due within seconds.
local function wait(seconds)
    state.now = state.now + seconds
    for _ = 1, 20 do
        local keep, ran = {}, false
        local due = state.timers
        state.timers = {}
        for _, t in ipairs(due) do
            if t.cancelled or t.ticker then
                -- dropped
            elseif t.delay <= seconds then
                ran = true
                t.fn()
            else
                keep[#keep + 1] = t
            end
        end
        for _, t in ipairs(state.timers) do keep[#keep + 1] = t end
        state.timers = keep
        if not ran then return end
    end
end

-- The player: 6256 Fishing Pole (weapon, fishing pole), 25 a sword.
local items = { [6256] = { 2, 20 }, [25] = { 2, 7 } }
env.GetInventoryItemID = function(_, slot) assert(slot == 16) return state.mainHand end
env.C_Item = {
    GetItemInfoInstant = function(id)
        local item = items[id]
        if not item then return nil end
        return id, "", "", "", 1, item[1], item[2]
    end,
    GetItemCount = function(id)
        if state.bagItems[id] then return 1 end
        for _, link in pairs(state.worn) do
            if tonumber(link:match("item:(%d+)")) == id then return 1 end
        end
        return state.counts[id] or 0
    end,
}
env.C_Spell = { GetSpellName = function(id) return id == 7620 and "Fishing" or nil end }
env.GetProfessions = function() return 1, 2, 3, 4, 5 end
env.GetProfessionInfo = function(index)
    assert(index == 4)
    return "Fishing", 0, state.skill, state.maxSkill
end
env.GetWeaponEnchantInfo = function() return state.enchant end
env.UnitChannelInfo = function() return state.channel end
env.UnitCastingInfo = function() return nil end
env.GetUnitSpeed = function() return state.speed end
env.UnitExists = function(unit) return unit == "mouseover" and state.mouseover end
env.GetMouseFoci = function() return { state.focus } end
env.SetOverrideBindingClick = function(owner, priority, key, name, which)
    assert(owner == env.AuroFishingBindings and priority == true and which == "LeftButton")
    state.bindings[key] = name
end
env.ClearOverrideBindings = function(owner)
    assert(owner == env.AuroFishingBindings)
    state.bindings = {}
end
env.GetNumLootItems = function() return state.loot end
env.LootSlot = function(slot) state.looted[#state.looted + 1] = slot end
env.CloseLoot = function() state.lootClosed = true end
-- Worn gear by slot (links), the bags (links by item ID), sound CVars and the loot window's links.
state.worn = { [1] = "|Hitem:100:0|h[Helm]|h", [16] = "|Hitem:6256:0|h[Fishing Pole]|h", [10] = "|Hitem:101|h[Gloves]|h" }
state.bagItems = {}
state.cvars = { Sound_SFXVolume = "0.4", Sound_MusicVolume = "0.6", Sound_AmbienceVolume = "0.5", Sound_EnableSFX = "1" }
state.lootLinks, state.fishingLoot, state.mapID = {}, true, 1411
env.GetInventoryItemLink = function(_, slot) return state.worn[slot] end
local function equipped(slot) return state.worn[slot] and tonumber(state.worn[slot]:match("item:(%d+)")) end
env.EquipItemByName = function(link, slot)
    assert(not state.combat, "no equipping in combat")
    local id = tonumber(link:match("item:(%d+)"))
    if not state.bagItems[id] then return end -- silent, as the game is
    local old = state.worn[slot]
    state.worn[slot], state.bagItems[id] = link, nil
    if old then state.bagItems[tonumber(old:match("item:(%d+)"))] = old end
    if slot == 16 then state.mainHand = id end
end
env.C_CVar = {
    GetCVar = function(name) return state.cvars[name] end,
    SetCVar = function(name, value) state.cvars[name] = value end,
}
env.GetLootSlotLink = function(slot) return state.lootLinks[slot] end
env.GetLootSlotInfo = function(slot)
    local link = state.lootLinks[slot]
    return "icon", link and link:match("%[(.-)%]"), slot == 1 and 2 or 1
end
env.IsFishingLoot = function() return state.fishingLoot end
env.C_Map = {
    GetBestMapForUnit = function() return state.mapID end,
    GetMapInfo = function(id) return { name = id == 1411 and "Durotar" or "Elwynn Forest" } end,
}

local created = client.install(env)
env.WorldFrame = client.widget("Frame", "WorldFrame")
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.LibStub = setmetatable({}, { __call = function(_, name, silent)
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function(value) return value == secret end,
        CanAccessTable = function(t) return t ~= secret end } }
end, __index = realLibStub })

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
local engine, fishing = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
env.AuroEngine = env.AuroEngine or engine
for _, file in ipairs({ "Data", "Cast", "Gear", "Log", "Core" }) do
    load("AuroFishing/" .. file .. ".lua", "AuroFishing", fishing)
end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
wait(0)
local function fire(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end
local function said(fragment)
    for _, line in ipairs(state.output) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end
local function command(text) env.SlashCmdList.AUROENGINE("fishing " .. text) end
local button, owner = env.AuroFishingCastButton, env.AuroFishingBindings
local function press(which) fire("GLOBAL_MOUSE_DOWN", which or "LeftButton") end
local function release(which) fire("GLOBAL_MOUSE_UP", which or "LeftButton") end

-- Off by default; the frames are made at setup.
assert(engine.modules.AuroFishing and engine.modules.AuroFishing.status == "ready", "AuroFishing registered")
assert(not engine:IsModuleEnabled("AuroFishing"), "off by default")
assert(button and owner and button.template:find("SecureActionButtonTemplate", 1, true))
assert(owner.drivers.combat == "[combat] combat; safe" and button.drivers.combat == "[combat] combat; safe")
assert(owner.attributes["_onstate-combat"]:find("ClearBindings", 1, true))
assert(button.attributes["_onstate-combat"]:find("SetAttribute(\"type\", nil)", 1, true))
local selfTest = dofile("dev/tests/support/selftest.lua")
assert(selfTest(engine, "AuroFishing") == "pass The cast button and binding owner exist.")
press(); release(); press()
assert(next(state.bindings) == nil, "nothing while off")
command("status")
assert(said("turn AuroFishing on first"))
assert(env.SLASH_AUROUI_AFISHING1 == "/afishing", "the shortcut")

assert(engine:SetModuleEnabled("AuroFishing", true))

-- Double click (default): the first click arms the binding, the second press casts.
press(); release()
assert(state.bindings.BUTTON1 == "AuroFishingCastButton", "armed after the first click")
assert(button.attributes.type == "spell" and button.attributes.spell == "Fishing" and button.attributes.useOnKeyDown)
wait(0.2)
press()
button.scripts.PostClick(button, "LeftButton", true)
assert(next(state.bindings) == nil, "cleared after the cast")
release()
-- A second click too late: the binding goes.
state.now = state.now + 5
press(); release()
assert(state.bindings.BUTTON1)
wait(0.5)
assert(next(state.bindings) == nil, "the window passed")

-- The readiness rules.
local function blockedBy(set, reset, why)
    set()
    press(); release()
    assert(next(state.bindings) == nil, why)
    assert(fishing:Blocker() or fishing:CursorBlocker(), why)
    reset()
    wait(1)
end
blockedBy(function() state.mainHand = 25 end, function() state.mainHand = 6256 end, "no pole")
blockedBy(function() state.speed = 7 end, function() state.speed = 0 end, "moving")
blockedBy(function() state.speed = secret end, function() state.speed = 0 end, "restricted speed")
blockedBy(function() state.channel = "Fishing" end, function() state.channel = nil end, "already fishing")
blockedBy(function() state.channel = secret end, function() state.channel = nil end, "restricted channel")
blockedBy(function() state.mouseover = true end, function() state.mouseover = false end, "on a unit")
blockedBy(function() state.focus = env.UIParent end, function() state.focus = nil end, "on a window")
state.focus = env.WorldFrame
press(); release()
assert(state.bindings.BUTTON1, "WorldFrame under the cursor is the world")
fishing.ClearBinding()
state.focus = nil
-- Another button does nothing; it clears an armed binding.
press(); release()
press("RightButton")
assert(next(state.bindings) == nil)
wait(1)

-- Combat clears the binding and stops arming.
press(); release()
assert(state.bindings.BUTTON1)
state.combat = true
fire("PLAYER_REGEN_DISABLED")
press(); release()
assert(fishing:Blocker() == "Casting waits for combat to end.")
state.combat = false
fire("PLAYER_REGEN_ENABLED")
state.bindings = {}
wait(1)
-- Moving or starting a cast clears it.
press(); release()
fire("PLAYER_STARTED_MOVING")
assert(next(state.bindings) == nil)
wait(1)

-- Single click: the press arms, the release casts, then it clears.
assert(engine:SetOption("AuroFishing", "click", "single"))
press()
assert(state.bindings.BUTTON1 and button.attributes.useOnKeyDown == false)
button.scripts.PostClick(button, "LeftButton", false)
assert(next(state.bindings) == nil)
release()
wait(0)
-- Another button.
assert(engine:SetOption("AuroFishing", "button", "Button4"))
press("Button4")
assert(state.bindings.BUTTON4 == "AuroFishingCastButton")
release("Button4")
wait(0)
assert(next(state.bindings) == nil, "cleared just after the release")
assert(engine:SetOption("AuroFishing", "button", "LeftButton"))
assert(engine:SetOption("AuroFishing", "click", "double"))

-- PreClick refuses a click that no longer qualifies.
press(); release()
state.speed = 3
button.scripts.PreClick(button)
assert(button.attributes.type == nil and next(state.bindings) == nil)
state.speed = 0
wait(1)

-- Lures: 6529 (25, skill 1), 6532 (75, skill 100), 6533 (100, skill 100).
state.counts = { [6529] = 3, [6532] = 2, [6533] = 1 }
assert(fishing:LureFor() == 6529, "smart below the maximum: the weakest the skill allows")
state.skill = 120
assert(#fishing:Lures() == 3 and fishing:LureFor() == 6529)
assert(engine:SetOption("AuroFishing", "lureChoice", "strongest"))
assert(fishing:LureFor() == 6533)
press(); release()
assert(button.attributes.type == "item" and button.attributes.item == "item:6533"
    and button.attributes["target-slot"] == 16 and button.attributes.spell == nil)
fishing.ClearBinding()
state.enchant = true
assert(fishing:LureFor() == nil, "the pole has a lure")
state.enchant = false
assert(engine:SetOption("AuroFishing", "lureChoice", "smart"))
state.skill = 150
assert(fishing:LureFor() == nil, "smart saves lures at full skill")
assert(engine:SetOption("AuroFishing", "lureChoice", "weakest"))
assert(fishing:LureFor() == 6529)
assert(engine:SetOption("AuroFishing", "lures", false))
assert(fishing:LureFor() == nil)
assert(engine:SetOption("AuroFishing", "lures", true))

-- Loot: taken while a pole is equipped; the window blocks casting.
state.loot = 3
fire("LOOT_READY")
press(); release()
assert(next(state.bindings) == nil, "no casting while loot is open")
fire("LOOT_OPENED")
assert(table.concat(state.looted, ",") == "3,2,1" and state.lootClosed)
fire("LOOT_CLOSED")
state.looted, state.lootClosed = {}, nil
state.mainHand = 25
fire("LOOT_OPENED")
assert(#state.looted == 0, "not without a pole")
fire("LOOT_CLOSED")
state.mainHand = 6256
assert(engine:SetOption("AuroFishing", "autoLoot", false))
fire("LOOT_OPENED")
assert(#state.looted == 0, "turned off")
fire("LOOT_CLOSED")
assert(engine:SetOption("AuroFishing", "autoLoot", true))
env.LootSlot = function() error("restricted") end
fire("LOOT_OPENED")
assert(said("Looting failed"))
fire("LOOT_CLOSED")
env.LootSlot = function(slot) state.looted[#state.looted + 1] = slot end
wait(1)

-- Pause, resume and status.
command("pause")
assert(said("paused"))
press(); release()
assert(next(state.bindings) == nil)
command("")
assert(said("Fishing is paused"))
command("resume")
command("status")
assert(said("Ready: double-click left mouse") and said("Lures you can use in your bags: 6."))
command("nonsense")
assert(said("use /auro fishing"))
env.SlashCmdList.AUROUI_AFISHING("status")

-- Repair.
local fixed = fishing:Repair({ button = "Nose", click = "triple", window = 5, lures = "yes", lureChoice = "best",
    autoLoot = true, loudSplash = false, splashVolume = 7, quietOthers = true, catchLog = true })
table.sort(fixed)
assert(table.concat(fixed, ",") == "button,click,lureChoice,lures,splashVolume,window", table.concat(fixed, ","))

-- Gear (FSH-05): save what you wear, swap it on, swap back.
state.output = {}
command("gear")
assert(said("No fishing gear saved yet"))
state.mainHand = 25
command("gear save")
assert(said("Equip your fishing pole first"))
state.mainHand = 6256
state.worn[3] = "|Hitem:102|h[Fishing Shoulders]|h"
command("gear save")
assert(said("fishing gear (4 items)"), state.output[#state.output])
-- Change into everyday gear: the pole, helm and shoulders go to the bags.
state.bagItems = { [6256] = state.worn[16], [100] = state.worn[1], [102] = state.worn[3] }
state.worn = { [1] = "|Hitem:200|h[Crown]|h", [16] = "|Hitem:25|h[Sword]|h", [10] = "|Hitem:101|h[Gloves]|h" }
state.mainHand = 25
command("gear")
assert(said("Fishing gear on (3 items)"), state.output[#state.output])
assert(equipped(16) == 6256 and equipped(1) == 100 and equipped(3) == 102 and equipped(10) == 101)
assert(fishing:WearingGear())
command("gear")
assert(said("Your usual gear is back on (2 items)"), state.output[#state.output])
assert(equipped(16) == 25 and equipped(1) == 200 and not fishing:WearingGear())
-- Shoulders stay on (the slot was empty before); a missing item is said.
state.bagItems[6256] = nil
command("gear")
assert(said("1 could not be found in your bags"), state.output[#state.output])
command("gear")
state.combat = true
assert(fishing:SwapGear() == "Gear can't be changed in combat.")
state.combat = false
command("gear clear")
assert(not fishing:HasGear())
command("gear nonsense")
assert(said("use /auro fishing gear"))
state.worn = { [16] = "|Hitem:6256:0|h[Fishing Pole]|h" }
state.mainHand = 6256

-- Louder splashes (FSH-06): off by default.
local function channel(event, spellID) fire(event, "player", "guid", spellID) end
channel("UNIT_SPELLCAST_CHANNEL_START", 7620)
assert(state.cvars.Sound_SFXVolume == "0.4" and not fishing:SoundBoosted(), "off by default")
channel("UNIT_SPELLCAST_CHANNEL_STOP", 7620)
assert(engine:SetOption("AuroFishing", "loudSplash", true))
channel("UNIT_SPELLCAST_CHANNEL_START", 12345)
assert(state.cvars.Sound_SFXVolume == "0.4", "not for other channels")
channel("UNIT_SPELLCAST_CHANNEL_START", secret)
assert(state.cvars.Sound_SFXVolume == "0.4", "not for a restricted spell")
channel("UNIT_SPELLCAST_CHANNEL_START", 7620)
assert(state.cvars.Sound_SFXVolume == "1" and state.cvars.Sound_MusicVolume == "0"
    and state.cvars.Sound_AmbienceVolume == "0")
channel("UNIT_SPELLCAST_CHANNEL_STOP")
wait(5)
channel("UNIT_SPELLCAST_CHANNEL_START", 7620)
channel("UNIT_SPELLCAST_CHANNEL_STOP")
wait(5)
assert(state.cvars.Sound_SFXVolume == "1", "a cast soon after keeps it up")
wait(fishing.SOUND_RESTORE)
assert(state.cvars.Sound_SFXVolume == "0.4" and state.cvars.Sound_MusicVolume == "0.6"
    and state.cvars.Sound_AmbienceVolume == "0.5", "back after the last cast")
-- Combat brings them back at once; so does the pole coming off.
channel("UNIT_SPELLCAST_CHANNEL_START", 7620)
state.combat = true
fire("PLAYER_REGEN_DISABLED")
assert(state.cvars.Sound_SFXVolume == "0.4")
state.combat = false
fire("PLAYER_REGEN_ENABLED")
channel("UNIT_SPELLCAST_CHANNEL_START", 7620)
state.mainHand = 25
fire("PLAYER_EQUIPMENT_CHANGED", 16)
assert(state.cvars.Sound_SFXVolume == "0.4")
state.mainHand = 6256
assert(engine:SetOption("AuroFishing", "quietOthers", false))
assert(engine:SetOption("AuroFishing", "splashVolume", 0.8))
channel("UNIT_SPELLCAST_CHANNEL_START", 7620)
assert(state.cvars.Sound_SFXVolume == "0.8" and state.cvars.Sound_MusicVolume == "0.6")
assert(engine:SetOption("AuroFishing", "loudSplash", false))
assert(state.cvars.Sound_SFXVolume == "0.4", "turning it off restores")
assert(engine:SetOption("AuroFishing", "loudSplash", true))
assert(engine:SetOption("AuroFishing", "quietOthers", true))
wait(fishing.SOUND_RESTORE)

-- Catch log (FSH-07): counted per zone before auto-loot takes it.
state.output = {}
state.looted = {}
state.lootLinks = { "|Hitem:6291|h[Raw Brilliant Smallfish]|h", "|Hitem:6358|h[Oily Blackmouth]|h" }
state.loot = 2
fire("LOOT_OPENED")
fire("LOOT_CLOSED")
state.lootLinks = { "|Hitem:6291|h[Raw Brilliant Smallfish]|h" }
state.loot = 1
fire("LOOT_OPENED")
fire("LOOT_CLOSED")
assert(#state.looted == 3, "still looted")
state.fishingLoot = false
fire("LOOT_OPENED")
fire("LOOT_CLOSED")
state.fishingLoot = true
state.lootLinks = { secret }
fire("LOOT_OPENED")
fire("LOOT_CLOSED")
command("log")
assert(said("Durotar: 2 catches.") and said("Raw Brilliant Smallfish x4 (200%)") and said("Oily Blackmouth x1 (50%)"),
    table.concat(state.output, " / "))
state.mapID = 12
command("log")
assert(said("No catches logged in Elwynn Forest yet."))
command("log all")
assert(said("Durotar: 2 catches."))
command("")
assert(said("Catches this session: 2."))
assert(engine:SetOption("AuroFishing", "catchLog", false))
state.lootLinks = { "|Hitem:6291|h[Raw Brilliant Smallfish]|h" }
fire("LOOT_OPENED")
fire("LOOT_CLOSED")
assert(engine:SetOption("AuroFishing", "catchLog", true))
assert(fishing.log.zones.Durotar.catches == 2 and not fishing.log.zones["Elwynn Forest"])
command("log clear")
command("log all")
assert(said("no catches logged yet."))
-- Damaged saved data is cleaned.
local damaged = { zones = { Durotar = { catches = 1, items = { [1] = { name = "x", count = 1 }, bad = 3 } }, [5] = {},
    Bad = { catches = "x" } } }
fishing.RepairLog(damaged)
assert(damaged.zones.Durotar.items[1] and not damaged.zones.Durotar.items.bad and not damaged.zones[5]
    and not damaged.zones.Bad)
state.mapID = 1411
state.loot = 0

-- Off: every binding goes, sound comes back and clicks do nothing.
channel("UNIT_SPELLCAST_CHANNEL_START", 7620)
assert(state.cvars.Sound_SFXVolume == "0.8")
press(); release()
assert(state.bindings.BUTTON1)
assert(engine:SetModuleEnabled("AuroFishing", false))
assert(next(state.bindings) == nil and button.attributes.type == nil)
assert(state.cvars.Sound_SFXVolume == "0.4" and not fishing:SoundBoosted(), "sound restored when off")
wait(1)
press(); release()
assert(next(state.bindings) == nil, "nothing while off")
assert(#state.errors == 0, tostring(state.errors[1]))
print("AuroFishing: click-to-cast, readiness, combat, lures, loot, pause, status, repair, gear, sound, catch log"
    .. " and off passed")

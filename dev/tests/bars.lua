local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.KEY_PAGEUP = "Seite Auf"
env.GetUnitName = function() return "Test Character" end
env.IsLoggedIn = function() return false end
local state = { combat = false, errors = {} }
local secret = {}
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.LibStub = function(name, silent)
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function(value) return value == secret end } }
end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.print = function() end
local events = {}
env.CreateFrame = function()
    local frame = { events = {}, scripts = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    events[#events + 1] = frame
    return frame
end
env.hooksecurefunc = function(object, method, callback)
    local original = object[method]
    object[method] = function(self, ...)
        original(self, ...)
        callback(self, ...)
    end
end
local function label(initial)
    local object = { text = initial }
    function object:GetText() return self.text end
    function object:SetText(value)
        if self.failOn == value then error("blocked text") end
        self.text = value
    end
    return object
end
local first = label("SHIFT-1")
env.ActionButton1 = { HotKey = first }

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
for _, file in ipairs({ "Core", "Database", "Modules", "Secure", "Specialization", "Profiles", "Skin", "Layout", "Options", "Commands" }) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
load("AuroBars/Hotkeys.lua", "AuroBars", bars)
load("AuroBars/Core.lua", "AuroBars", bars)
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
assert(engine.modules.AuroBars.status == "ready" and first:GetText() == "SHIFT-1")
local controls = engine.modules.AuroBars.options.controls
assert(controls[1].label() == "Enable")
controls[1].action()
assert(controls[1].label() == "Disable")
assert(first:GetText() == "S1")
first:SetText("CTRL-SHIFT-2")
assert(first:GetText() == "CS2")
env.SlashCmdList.AUROENGINE("bars disable")
assert(first:GetText() == "CTRL-SHIFT-2")
first:SetText("ALT-3")
assert(first:GetText() == "ALT-3")
env.SlashCmdList.AUROENGINE("bars enable")
assert(first:GetText() == "A3")
first:SetText(secret)
assert(first:GetText() == secret)
first:SetText("s-4")
assert(first:GetText() == "S4")
first:SetText("CTRL-Page Up")
assert(first:GetText() == "CPU")
first:SetText("SHIFT-Seite Auf")
assert(first:GetText() == "SPU")
first:SetText("ALT-Mouse Button 10")
assert(first:GetText() == "AM10")
first:SetText("CTRL-Num Pad 9")
assert(first:GetText() == "CN9")
first:SetText("SHIFT-Page Up Extra")
assert(first:GetText() == "SPage Up Extra")
env.SlashCmdList.AUROENGINE("bars disable")
assert(first:GetText() == "SHIFT-Page Up Extra")
env.SlashCmdList.AUROENGINE("bars enable")
first.failOn = "S8"
first:SetText("SHIFT-8")
assert(first:GetText() == "SHIFT-8" and #state.errors == 1)
first.failOn = nil
first:SetText("SHIFT-9")
assert(first:GetText() == "S9")

local late = label("CTRL-5")
env.MultiBar5Button1 = { HotKey = late }
for _, frame in ipairs(events) do
    if frame.events.ADDON_LOADED then frame.scripts.OnEvent(frame, "ADDON_LOADED", "Blizzard_ActionBar") end
end
assert(late:GetText() == "C5")
state.combat = true
first:SetText("SHIFT-6")
assert(first:GetText() == "SHIFT-6" and engine.events.events.PLAYER_REGEN_ENABLED)
state.combat = false
engine.events.scripts.OnEvent(engine.events, "PLAYER_REGEN_ENABLED")
assert(first:GetText() == "S6")
state.combat = true
env.SlashCmdList.AUROENGINE("bars disable")
assert(first:GetText() == "S6")
state.combat = false
engine.events.scripts.OnEvent(engine.events, "PLAYER_REGEN_ENABLED")
assert(first:GetText() == "SHIFT-6" and late:GetText() == "CTRL-5")
print("AuroBars: native hotkeys, restoration and combat deferral passed")

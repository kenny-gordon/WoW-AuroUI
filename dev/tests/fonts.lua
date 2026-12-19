-- ENG-92: Blizzard's shared fonts in the suite font, recorded and given back.
local env = setmetatable({}, { __index = _G })
env._G = env
local combat = false
env.InCombatLockdown = function() return combat end

local function font(path, size, flags)
    local object = { path = path, size = size, flags = flags }
    function object:GetObjectType() return "Font" end
    function object:GetFont() return self.path, self.size, self.flags end
    function object:SetFont(p, s, f) self.path, self.size, self.flags = p, s, f; return true end
    return object
end
env.GameFontNormal = font("Fonts\\FRIZQT__.TTF", 12, "")
env.NumberFontNormal = font("Fonts\\ARIALN.TTF", 14, "OUTLINE")
env.ChatFontNormal = font("Fonts\\ARIALN.TTF", 14, "")
env.MyAddonFont = font("Fonts\\MORPHEUS.TTF", 20, "")
env.GameFontFake = { GetObjectType = function() return "Frame" end }

local listeners, queued = {}, {}
local engine = { settings = { blizzardFonts = false } }
engine.IsSecret = function() return false end
engine.Media = { GetFont = function() return "Interface\\AddOns\\AuroEngine\\Media\\Inter.ttf" end }
function engine:On(event, handler) listeners[event] = handler end
function engine:WhenSafe(key, work)
    if combat then queued[key] = work; return false end
    work()
    return true
end
local chunk
if setfenv then
    chunk = assert(loadfile("AuroEngine/BlizzardFonts.lua"))
    setfenv(chunk, env)
else
    chunk = assert(loadfile("AuroEngine/BlizzardFonts.lua", "t", env))
end
chunk("AuroEngine", engine)
local fonts = engine.BlizzardFonts
local INTER = "Interface\\AddOns\\AuroEngine\\Media\\Inter.ttf"

-- Only shared Font objects are listed.
local names = table.concat(fonts:Objects(), ",")
assert(names == "ChatFontNormal,GameFontNormal,NumberFontNormal", names)

-- Off by default: nothing changes.
assert(fonts:Apply() and env.GameFontNormal.path == "Fonts\\FRIZQT__.TTF")

-- On: the suite font at each object's own size and flags.
assert(fonts:SetEnabled(true))
assert(env.GameFontNormal.path == INTER and env.GameFontNormal.size == 12)
assert(env.NumberFontNormal.path == INTER and env.NumberFontNormal.flags == "OUTLINE")
assert(env.MyAddonFont.path == "Fonts\\MORPHEUS.TTF" and fonts:Count() == 3)

-- A new suite font follows.
INTER = "Interface\\AddOns\\AuroEngine\\Media\\Other.ttf"
engine.Media.GetFont = function() return INTER end
listeners.MediaChanged("font", "Other")
assert(env.GameFontNormal.path == INTER)

-- Something else changes one: it keeps that change.
env.ChatFontNormal:SetFont("Fonts\\SKURRI.TTF", 16, "")
listeners.MediaChanged("font", "Other")
assert(env.ChatFontNormal.path == "Fonts\\SKURRI.TTF" and fonts:Count() == 2)

-- Off: each gets its own font back.
assert(fonts:SetEnabled(false))
assert(env.GameFontNormal.path == "Fonts\\FRIZQT__.TTF" and env.GameFontNormal.size == 12)
assert(env.NumberFontNormal.path == "Fonts\\ARIALN.TTF" and env.NumberFontNormal.flags == "OUTLINE")
assert(env.ChatFontNormal.path == "Fonts\\SKURRI.TTF" and fonts:Count() == 0)

-- In combat the change waits.
combat = true
assert(fonts:SetEnabled(true))
assert(env.GameFontNormal.path == "Fonts\\FRIZQT__.TTF" and queued["AuroEngine:blizzardFonts"])
combat = false
queued["AuroEngine:blizzardFonts"]()
assert(env.GameFontNormal.path == INTER)

-- The Appearance page's toggle.
local settings = engine:BuildBlizzardFontSettings()
assert(settings[1].type == "header" and settings[2].type == "toggle" and settings[2].get() == true)
settings[2].set(false)
assert(env.GameFontNormal.path == "Fonts\\FRIZQT__.TTF")
print("AuroEngine: Blizzard shared fonts, recorded, followed, given back and deferred in combat passed")

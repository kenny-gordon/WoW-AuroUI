-- The engine look: pixel geometry and ScaleChanged, window fitting, the font
-- catalog with its cold-start fallback and retries, and the flat control kit.
-- Uses the shared client mock.
local client = dofile("dev/tests/support/client.lua")
local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.InCombatLockdown = function() return false end
env.geterrorhandler = function() return function(err) error(err, 0) end end
local created = client.install(env)
env.LibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.print = function() end

-- Timers run only when the test says so.
local timers = {}
env.C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end }
local function runTimers()
    local due = timers
    timers = {}
    for _, timer in ipairs(due) do timer.fn() end
    return #due
end

-- Fonts the client refuses (a cold start that has not streamed the file in).
local rejected = {}
local setFont = client.methods.SetFont
client.methods.SetFont = function(self, path, size, flags)
    if rejected[path] then return false end
    return setFont(self, path, size, flags)
end

-- Textures, which CreateFrame does not see.
local textures = {}
local createTexture = client.methods.CreateTexture
client.methods.CreateTexture = function(self, ...)
    local texture = createTexture(self, ...)
    textures[#textures + 1] = texture
    return texture
end

local engine = {}
for _, file in ipairs({ "Core", "Restricted", "Log", "Database", "Events", "Settings", "Secure", "Specialization",
    "Profiles", "Appearance", "Pixel", "Media", "Skin", "Widgets", "Dialogs", "AppearanceOptions", "LogWindow",
    "Gallery" }) do
    local chunk
    if setfenv then
        chunk = assert(loadfile("AuroEngine/" .. file .. ".lua"))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile("AuroEngine/" .. file .. ".lua", "t", env))
    end
    chunk("AuroEngine", engine)
end
assert(engine:InitializeDatabase())
local Pixel, Media, Skin, UI = engine.Pixel, engine.Media, engine.Skin, engine.UI
env.UIParent.width, env.UIParent.height = 1920, 1080

-- Pixels: one physical pixel at 1080p and UI scale 1 is 768/1080 UI units;
-- a scaled child gets the same physical pixel in its own coordinates.
local function near(a, b) return math.abs(a - b) < 1e-9 end
assert(near(Pixel:Scale(), 768 / 1080))
local child = client.widget("Frame", nil, env.UIParent)
child.scale = 2
assert(near(Pixel:Px(1, child), 768 / 1080 / 2))
assert(near(Pixel:Px(3), 3 * 768 / 1080))
assert(near(Pixel:Snap(1, env.UIParent), 768 / 1080))
env.GetPhysicalScreenSize = function() return 0, 0 end
assert(Pixel:Scale() == 1)
env.GetPhysicalScreenSize = function() return 1920, 1080 end

-- Skin:Flat borders are one physical pixel and re-snap on ScaleChanged; the
-- two scale events arrive together and repaint once.

local box = env.CreateFrame("Frame", nil, env.UIParent)
Skin:Flat(box, "surface", "border")
local edge
for _, object in ipairs(textures) do
    if object.parent == box and object.height < 1 then edge = object end
end
assert(edge and near(edge.height, 768 / 1080))
local scaleEvents = 0
engine:On("ScaleChanged", function() scaleEvents = scaleEvents + 1 end)
local watcher = client.find(created, function(object) return object.events.UI_SCALE_CHANGED end)
assert(watcher and watcher.events.DISPLAY_SIZE_CHANGED)
env.GetPhysicalScreenSize = function() return 3840, 2160 end
watcher.scripts.OnEvent(watcher, "UI_SCALE_CHANGED")
watcher.scripts.OnEvent(watcher, "DISPLAY_SIZE_CHANGED")
assert(scaleEvents == 0 and runTimers() == 1 and scaleEvents == 1)
assert(near(edge.height, 768 / 2160))

-- Windows shrink to fit a small screen (never below half) and grow back.
local window = env.CreateFrame("Frame", nil, env.UIParent)
window:SetSize(860, 600)
Pixel:RegisterWindow(window)
assert(window:GetScale() == 1)
env.UIParent.width, env.UIParent.height = 892, 332
watcher.scripts.OnEvent(watcher, "UI_SCALE_CHANGED")
runTimers()
assert(near(window:GetScale(), 300 / 600))
env.UIParent.width, env.UIParent.height = 400, 200
window:Hide(); window:Show()
assert(window:GetScale() == 0.5)
env.UIParent.width, env.UIParent.height = 1920, 1080
window:Hide(); window:Show()
assert(window:GetScale() == 1)

-- Fonts: Blizzard's Friz Quadrata by default, the type scale, and a saved choice.
assert(Media:GetFontName() == "Friz Quadrata" and Media:IsFont("Inter") and not Media:IsFont("Comic"))
assert(Media:Size("title") == 16 and Media:Size("body") == 11 and Media:Size(14) == 14)
local text = UI.Text(box, "Hello", "heading")
local path, size = text:GetFont()
assert(path == Media:GetFont("Friz Quadrata") and path == env.STANDARD_TEXT_FONT and size == 13 and text:GetText() == "Hello")
local changes = {}
engine:On("MediaChanged", function(kind, name) changes[#changes + 1] = kind .. ":" .. name end)
assert(not Media:SetFontName("Comic"))
assert(Media:SetFontName("Arial Narrow") and changes[1] == "font:Arial Narrow")
assert(engine.settings.appearance.font == "Arial Narrow" and text:GetFont() == Media:GetFont("Arial Narrow"))
assert(Media:SetFontName("Inter"))

-- A cold font falls back to the game font, retries at 0.5, 2 and 5 seconds,
-- logs once when it gives up, and recovers on the next retry that loads.
local inter = Media:GetFont("Inter")
rejected[inter] = true
timers = {}
local cold = UI.Text(box, "Cold", "body")
assert(cold:GetFont() == env.STANDARD_TEXT_FONT and Media:CountFallbacks() >= 1)
assert(#timers == 1 and timers[1].delay == 0.5)
runTimers()
assert(#timers == 1 and timers[1].delay == 2)
runTimers()
assert(#timers == 1 and timers[1].delay == 5)
local warnings = #engine.Log.entries
runTimers()
assert(#timers == 0 and #engine.Log.entries == warnings + 1)
assert(cold:GetFont() == env.STANDARD_TEXT_FONT)
rejected[inter] = nil
Media:RetryFonts()
assert(cold:GetFont() == inter and Media:CountFallbacks() == 0)

-- Toggle: the accent mark follows get(); a disabled toggle ignores clicks.
local flag = false
local toggle = UI.Toggle(box, "Flag", function() return flag end, function(value) flag = value end)
assert(not toggle.mark:IsShown())
toggle:Click()
assert(flag and toggle.mark:IsShown())
toggle:Disable()
toggle:Click()
assert(flag and toggle.mark:IsShown())

-- ConfirmButton: the first click arms, the second confirms, time disarms.
local confirmed = 0
local confirm = UI.ConfirmButton(box, "Clear", 80, 22, function() confirmed = confirmed + 1 end)
confirm:Click()
assert(confirmed == 0 and confirm:GetText() == "Click again to confirm")
confirm:Click()
assert(confirmed == 1 and confirm:GetText() == "Clear")
confirm:Click()
runTimers()
assert(confirm:GetText() == "Clear")
confirm:Click()
assert(confirmed == 1)
confirm:SetAction("Reset", function() confirmed = 10 end)
assert(confirm:GetText() == "Reset")
confirm:Click(); confirm:Click()
assert(confirmed == 10)

-- Cycle: arrows step through choices and stop at the ends.
local choice = "a"
local choices = { { value = "a", label = "Alpha" }, { value = "b", label = "Beta" } }
local cycle = UI.Cycle(box, 160, 22, choices, function() return choice end, function(value) choice = value end)
assert(cycle:GetText() == "Alpha" and not cycle.previous:IsEnabled() and cycle.next:IsEnabled())
cycle.next:Click()
assert(choice == "b" and cycle:GetText() == "Beta" and not cycle.next:IsEnabled())
cycle.previous:Click()
assert(choice == "a")
local empty = UI.Cycle(box, 160, 22, {}, function() end, function() end)
assert(empty:GetText() == "No choices available" and not empty:IsEnabled())

-- Slider: values snap to the step and whole numbers show without decimals.
local width = 250
local slider = UI.Slider(box, "Width", 100, 400, 5, function() return width end, function(value) width = value end)
assert(slider.value:GetText() == "250")
slider.slider:SetValue(252.4)
assert(width == 250 and slider.value:GetText() == "250")
slider.slider:SetValue(263)
assert(width == 265 and (not math.type or math.type(width) == "integer"))

-- The diagnostics window: filters keep an accent border, Clear confirms.
engine.Log:Warn("AuroEngine", "test.warn", "A warning")
engine.Log:Error("AuroEngine", "test.error", "An error")
local logs = engine:ShowLogs("error")
assert(logs:IsShown() and logs.text:GetText():find("An error", 1, true))
assert(not logs.text:GetText():find("A warning", 1, true))
assert(Skin:GetRoles(logs.buttons[2]) == "control" and select(2, Skin:GetRoles(logs.buttons[2])) == "accent")
assert(select(2, Skin:GetRoles(logs.buttons[1])) == "border")
logs.buttons[1]:Click()
assert(logs.filter == nil and logs.text:GetText():find("A warning", 1, true))
logs.clear:Click(); logs.clear:Click()
assert(#engine.Log.entries == 0)

-- A long text is shown in parts, cut at line ends: the client leaves a
-- multi-line box with too much text blank.
local copied = UI.CopyText(env.UIParent)
copied:SetText("short")
assert(copied.edit:GetText() == "short" and not copied.next:IsShown())
assert(copied.area.scrollChild == copied.edit, "the edit box scrolls itself")
local long = ("one line of a long report\n"):rep(400)
copied:SetText(long)
assert(#copied.parts == 3 and table.concat(copied.parts) == long and copied.next:IsShown())
for i, part in ipairs(copied.parts) do
    assert(#part <= UI.COPY_PART and (i == #copied.parts or part:sub(-1) == "\n"))
end
copied.next:Click()
assert(copied.part == 2 and copied.edit:GetText() == copied.parts[2] and copied.previous:IsEnabled())
copied:SetText(long, true)
assert(copied.part == 3 and not copied.next:IsEnabled(), "chat opens at its end")
copied:SetText(("\195\169"):rep(UI.COPY_PART))
assert(table.concat(copied.parts) == ("\195\169"):rep(UI.COPY_PART))
for _, part in ipairs(copied.parts) do assert(part:byte(1) == 195, "never inside a character") end

-- The control gallery opens and closes, all flat controls.
local gallery = engine:ShowControls()
assert(gallery:IsShown() and gallery == env.AuroEngineGallery)
engine:ShowControls()
assert(not gallery:IsShown())

-- Nothing the kit made uses a Blizzard template.
for _, object in ipairs(created) do assert(object.template == nil, "template " .. tostring(object.template)) end

print("AuroEngine: pixels, scale changes, window fitting, fonts, flat controls, diagnostics and gallery passed")

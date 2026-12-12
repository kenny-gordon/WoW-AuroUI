-- AuroEngine layout editor, shared skin and engine settings pages.
local env = setmetatable({}, { __index = _G })
env._G = env
env.UIParent, env.UISpecialFrames, env.SlashCmdList = {}, {}, {}
function env.UIParent:GetCenter() return 500, 300 end
function env.UIParent:GetEffectiveScale() return 1 end
function env.UIParent:GetWidth() return 1000 end
function env.UIParent:GetHeight() return 600 end
env.GetUnitName = function() return "Test Character" end
env.IsLoggedIn = function() return false end
env.UnitClass = function() return "Mage", "MAGE" end
env.LibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
local state = { combat = false, now = 10, output = {}, errors = {}, timers = {} }
env.InCombatLockdown = function() return state.combat end
env.GetTime = function() return state.now end
env.C_Timer = { After = function(delay, fn) state.timers[#state.timers + 1] = { at = state.now + delay, fn = fn } end }
env.print = function(message) state.output[#state.output + 1] = message end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.StaticPopupDialogs = {}
env.StaticPopup_Show = function() return {} end

local function last() return state.output[#state.output] or "" end
local function runTimers()
    local due = state.timers
    state.timers = {}
    for _, timer in ipairs(due) do
        if timer.at <= state.now then timer.fn() else state.timers[#state.timers + 1] = timer end
    end
end

local allFrames = {}
local function widget()
    local object = { scripts = {}, events = {}, hidden = false }
    local noop = { "SetAllPoints", "SetFrameLevel", "SetWidth", "SetAutoFocus", "SetMaxLetters", "ClearFocus",
        "SetClampedToScreen", "SetFrameStrata", "SetMovable", "EnableMouse", "RegisterForDrag", "SetJustifyH",
        "SetWordWrap", "SetValueStep", "SetObeyStepOnDrag", "RegisterForClicks" }
    for _, name in ipairs(noop) do object[name] = function() end end
    function object:SetSize(width, height) self.width, self.height = width, height end
    function object:SetHeight(height) self.height = height end
    function object:SetPoint(...) self.point = { ... } end
    function object:ClearAllPoints() self.point = nil end
    function object:GetCenter() return self.centerX or 500, self.centerY or 300 end
    function object:GetEffectiveScale() return 1 end
    function object:StartMoving() self.moving = true end
    function object:StopMovingOrSizing() self.moving = false end
    function object:SetScrollChild(child) self.scrollChild = child end
    function object:SetVerticalScroll(value) self.scroll = value end
    function object:SetBackdrop(backdrop) self.backdrop = backdrop end
    function object:SetBackdropColor(...) self.backdropColor = { ... } end
    function object:SetBackdropBorderColor(...) self.borderColor = { ... } end
    function object:SetTextColor(...) self.textColor = { ... } end
    function object:SetColorTexture(...) self.colorTexture = { ... } end
    function object:SetMinMaxValues(minimum, maximum) self.minimum, self.maximum = minimum, maximum end
    function object:SetChecked(value) self.checked = value end
    function object:GetChecked() return self.checked end
    function object:SetValue(value)
        self.value = value
        if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
    end
    function object:SetText(value)
        self.text = value
        if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
    end
    function object:GetText() return self.text or "" end
    function object:SetScript(name, fn) self.scripts[name] = fn end
    function object:RegisterEvent(name) self.events[name] = true end
    function object:UnregisterEvent(name) self.events[name] = nil end
    function object:Hide()
        local wasShown = not self.hidden
        self.hidden = true
        if wasShown and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function object:Show()
        self.hidden = false
        if self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function object:IsShown() return not self.hidden end
    function object:CreateFontString() return widget() end
    function object:CreateTexture() return widget() end
    return object
end
local movers = {}
env.CreateFrame = function(kind, name, _, template)
    local frame = widget()
    frame.kind, frame.template = kind, template
    allFrames[#allFrames + 1] = frame
    if kind == "Button" and not name and template == "BackdropTemplate" then movers[#movers + 1] = frame end
    if name then env[name] = frame end
    return frame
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
local engine = {}
for _, file in ipairs({ "Core", "Database", "Modules", "Secure", "Specialization", "Profiles", "Skin", "Layout", "ModuleOptions", "Options",
    "Commands" }) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
local function fireAll(event)
    for _, frame in ipairs(allFrames) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event) end
    end
end

-- Reserved names and commands.
assert(not pcall(engine.RegisterModule, engine, "Layout", { setup = function() end }))
assert(not pcall(engine.RegisterModule, engine, "Example", {
    setup = function() end, command = "unlock", onCommand = function() end }))
assert(not pcall(engine.RegisterModule, engine, "Example", { setup = function() end,
    settings = { { type = "select", label = "Bad", get = function() end, set = function() end } } }))

-- A test module with two movable frames, registered like a real module.
local db
local applied = 0
local module = engine:RegisterModule("Example", {
    minApi = 2,
    defaults = { shown = true, positions = { one = { x = 10, y = 20 }, two = { x = -40, y = 0 } } },
    setup = function(settings)
        db = settings
        engine.Layout:Register("Example", "one", {
            label = "First", default = { x = 10, y = 20 },
            get = function() return db.positions.one end,
            size = function() return 120, 30 end,
            apply = function() applied = applied + 1 end,
        })
        engine.Layout:Register("Example", "two", {
            label = "Second", default = { x = -40, y = 0 },
            get = function() return db.positions.two end,
            size = function() return 80, 20 end,
            isActive = function() return db.shown end,
            apply = function() applied = applied + 1 end,
        })
    end,
})
local events = engine.events
events.scripts.OnEvent(events, "ADDON_LOADED", "AuroEngine")
events.scripts.OnEvent(events, "PLAYER_LOGIN")
assert(module.status == "ready" and #state.errors == 0)

-- Registration validation.
local function register(key, spec) return pcall(engine.Layout.Register, engine.Layout, "Example", key, spec) end
local spec = { label = "X", default = { x = 0, y = 0 }, get = function() end, size = function() end,
    apply = function() end }
assert(not register("one", spec))
assert(not register("bad key", spec))
assert(not register("three", { label = "X", get = spec.get, size = spec.size, apply = spec.apply }))
assert(not register("three", { label = "", default = spec.default, get = spec.get, size = spec.size,
    apply = spec.apply }))

-- Defaults are stored in the engine profile.
local saved = env.AuroEngineDB.profiles.Default
assert(saved.appearance.palette == "charcoal" and saved.appearance.accent == "gold"
    and saved.appearance.opacity == 1)
assert(saved.layout.grid == false and saved.layout.gridSize == 32 and saved.layout.snap == false)

-- Unlocking shows a labeled mover per active entry and the toolbar.
assert(not engine.Layout:IsUnlocked())
env.SlashCmdList.AUROENGINE("unlock")
assert(engine.Layout:IsUnlocked() and #movers == 2)
local one, two = movers[1], movers[2]
assert(one.key == "one" and one.label.text == "Example: First" and one.width == 120 and one.height == 30)
assert(one.point[4] == 10 and one.point[5] == 20 and not two.hidden)
local toolbar = env.AuroEngineLayoutToolbar
assert(toolbar and not toolbar.hidden and toolbar.title.text:find("drag to move", 1, true))
assert(toolbar.grid.text == "Grid: off" and toolbar.snap.text == "Snap: off")
local accent = engine.Skin.colors.accent
assert(one.borderColor[1] == accent[1] and one.borderColor[2] == accent[2])

-- Inactive entries lose their mover; refresh brings it back.
db.shown = false
engine.Layout:Refresh()
assert(two.hidden and not one.hidden)
db.shown = true
engine.Layout:Refresh()
assert(not two.hidden)

-- Dragging saves whole-number centre offsets and applies through WhenSafe.
one.scripts.OnDragStart(one)
assert(one.moving)
one.centerX, one.centerY = 612.4, 247.6
one.scripts.OnDragStop(one)
assert(db.positions.one.x == 112 and db.positions.one.y == -52 and applied == 1)
assert(one.point[4] == 112 and one.point[5] == -52)

-- Snapping rounds the dropped centre to the grid.
env.SlashCmdList.AUROENGINE("grid")
assert(saved.layout.grid and last():find("grid on", 1, true))
toolbar.snap.scripts.OnClick()
assert(saved.layout.snap and toolbar.snap.text == "Snap: on" and toolbar.grid.text == "Grid: on")
one.scripts.OnDragStart(one)
one.centerX, one.centerY = 547, 270
one.scripts.OnDragStop(one)
assert(db.positions.one.x == 32 and db.positions.one.y == -32)
assert(engine.Layout:SetOption("gridSize", 20))
one.scripts.OnDragStart(one)
one.centerX, one.centerY = 547, 270
one.scripts.OnDragStop(one)
assert(db.positions.one.x == 40 and db.positions.one.y == -20)
assert(not engine.Layout:SetOption("gridSize", 7) and not engine.Layout:SetOption("gridSize", 20.5))
assert(not engine.Layout:SetOption("unknown"))

-- The grid is drawn while unlocked, with accent centre lines, and repaints with the skin.
local gridFrame
for _, frame in ipairs(allFrames) do
    if frame.lines then gridFrame = frame end
end
assert(gridFrame and not gridFrame.hidden and gridFrame.size == 20)
local gridLines = gridFrame.lines
assert(#gridLines == (2 * 25 + 1) + (2 * 15 + 1))
local centre
for _, texture in ipairs(gridLines) do
    if texture.point and texture.point[4] == 0 and texture.point[5] == 0 and texture.width == 1 then
        centre = texture
    end
end
assert(centre and centre.colorTexture[1] == accent[1] and centre.colorTexture[4] == 0.6)

-- Combat refuses unlocking and resets, closes the editor and discards drags.
two.scripts.OnDragStart(two)
two.centerX, two.centerY = 900, 100
state.combat = true
fireAll("PLAYER_REGEN_DISABLED")
assert(not engine.Layout:IsUnlocked() and one.hidden and two.hidden and not two.moving)
assert(db.positions.two.x == -40 and db.positions.two.y == 0)
assert(toolbar.hidden and last():find("closed for combat", 1, true))
local ok, failure = engine.Layout:SetUnlocked(true)
assert(not ok and failure:find("combat", 1, true))
ok, failure = engine.Layout:Reset()
assert(not ok and failure:find("combat", 1, true))
state.combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(not engine.Layout:IsUnlocked())

-- Escape (hiding the toolbar) locks the editor.
assert(engine.Layout:SetUnlocked(true))
toolbar:Hide()
assert(not engine.Layout:IsUnlocked() and one.hidden)

-- Resets: one owner, all owners, unknown owner, case-insensitive command.
db.positions.one.x, db.positions.two.x = 300, 300
applied = 0
env.SlashCmdList.AUROENGINE("positions example")
assert(db.positions.one.x == 10 and db.positions.one.y == 20 and db.positions.two.x == -40)
assert(applied == 2 and last():find("reset 2 frame positions for Example", 1, true))
env.SlashCmdList.AUROENGINE("positions nobody")
assert(last():find("no movable frames", 1, true))
db.positions.one.x = 5
env.SlashCmdList.AUROENGINE("positions")
assert(db.positions.one.x == 10 and last():find("reset 2 frame positions.", 1, true))

-- Skin: validation, class accent, listeners and failures.
local Skin = engine.Skin
assert(not Skin:Set("opacity", 0.2) and not Skin:Set("opacity", "1") and not Skin:Set("accent", "pink"))
assert(Skin:Set("accent", "class"))
assert(accent[1] == 0.25 and accent[2] == 0.78 and accent[3] == 0.92)
assert(toolbar.title.textColor[1] == 0.25)
local calls = 0
local remove = Skin:OnChange(function() calls = calls + 1 end)
local removeBroken = Skin:OnChange(function() error("listener broke") end)
assert(Skin:Set("palette", "steel") and calls == 1)
assert(#state.errors == 1 and state.errors[1]:find("listener broke", 1, true))
remove()
removeBroken()
assert(Skin:Set("palette", "plum") and calls == 1 and #state.errors == 1)
assert(Skin.colors.opaque[4] == 1 and Skin.colors.opaque[1] == 0.07)

-- Options window: engine pages appear before modules, and work through the UI.
env.SlashCmdList.AUROENGINE("")
local options = env.AuroEngineOptions
local nav = options.navigation
assert(nav[2].pageName == "Profiles" and nav[3].pageName == "Layout" and nav[4].pageName == "Appearance"
    and nav[5].pageName == "Example")
assert(options.backdropColor[4] == 1)
engine:SelectOptionsPage("Appearance")
local page = options.page
assert(page.title.text == "Appearance")
local paletteRow, accentRow, opacityRow, resetRow = page.rows[2], page.rows[3], page.rows[4], page.rows[5]
assert(paletteRow.kind == "select" and paletteRow.control.text == "Plum")
paletteRow.control.scripts.OnClick(paletteRow.control, "LeftButton")
assert(Skin:Get("palette") == "charcoal" and paletteRow.control.text == "Charcoal (default)")
paletteRow.control.scripts.OnClick(paletteRow.control, "RightButton")
assert(Skin:Get("palette") == "plum")
accentRow.control.scripts.OnClick(accentRow.control, "LeftButton")
assert(Skin:Get("accent") == "gold" and accentRow.control.text == "Gold (default)")
opacityRow.control:SetValue(0.6000001)
assert(Skin:Get("opacity") == 0.6 and opacityRow.value.text == "60%")

-- Confirmed buttons need a second click within three seconds.
resetRow.control.scripts.OnClick(resetRow.control)
assert(resetRow.control.text == "Click again to confirm" and Skin:Get("palette") == "plum")
state.now = state.now + 4
runTimers()
assert(resetRow.control.text == "Reset appearance")
resetRow.control.scripts.OnClick(resetRow.control)
state.now = state.now + 1
resetRow.control.scripts.OnClick(resetRow.control)
assert(Skin:Get("palette") == "charcoal" and Skin:Get("opacity") == 1 and resetRow.control.text == "Reset appearance")

-- The Layout page lists a reset per owner and toggles the editor.
engine:SelectOptionsPage("Layout")
assert(page.title.text == "Layout")
local labels = {}
for _, row in ipairs(page.rows) do
    if not row.hidden then labels[#labels + 1] = row.label and row.label.text or row.control.text end
end
assert(labels[#labels] == "Reset Example" and labels[#labels - 1] == "Reset all positions")
page.rows[2].control:SetChecked(true)
page.rows[2].control.scripts.OnClick(page.rows[2].control)
assert(engine.Layout:IsUnlocked())
assert(engine.Layout:SetUnlocked(false))

-- Search finds engine pages.
engine:SetOptionSearch("snap")
assert(page.title.text == "Layout" and page.rows[1].label.text == "Alignment")
engine:SetOptionSearch("")

-- An invalid saved appearance falls back without being overwritten, once.
saved.appearance.palette = "neon"
local before = #state.output
Skin:Apply()
Skin:Apply()
assert(Skin:Get("palette") == "charcoal" and saved.appearance.palette == "neon")
assert(#state.output == before + 1 and last():find("appearance is invalid", 1, true))
assert(#state.errors == 1)
print("AuroEngine: layout editor, skin, settings pages and commands passed")

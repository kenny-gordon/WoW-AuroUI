-- AuroEngine layout editor, shared skin and engine settings pages.
local client = dofile("dev/tests/support/client.lua")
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

local function last() return state.output[#state.output] or "" end
local function runTimers()
    local due = state.timers
    state.timers = {}
    for _, timer in ipairs(due) do
        if timer.at <= state.now then timer.fn() else state.timers[#state.timers + 1] = timer end
    end
end

local allFrames = {}
-- Movers are the frames the layout editor gives an entry. (A function, not
-- __len: Lua 5.1 ignores __len on tables.)
local function moverList()
    local found = {}
    for _, frame in ipairs(allFrames) do
        if frame.entry then found[#found + 1] = frame end
    end
    return found
end
local movers = setmetatable({}, { __index = function(_, index) return moverList()[index] end })
client.install(env, { onCreate = function(frame) allFrames[#allFrames + 1] = frame end })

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
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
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
    minApi = 1,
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
            -- Its own place in Blizzard Classic; Modern falls back to Aurochs.
            label = "Second", default = { aurochs = { x = -40, y = 0 },
                classic = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 4, y = -4 } },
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
-- Positions by layout need Aurochs, and only known layouts.
assert(not register("noAurochs", { label = "X", default = { classic = { x = 0, y = 0 } }, get = spec.get,
    size = spec.size, apply = spec.apply }))
assert(not register("unknownLayout", { label = "X", default = { aurochs = { x = 0, y = 0 }, retro = { x = 0, y = 0 } },
    get = spec.get, size = spec.size, apply = spec.apply }))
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
assert(engine.Layout:IsUnlocked() and #moverList() == 2)
local one, two = movers[1], movers[2]
assert(one.key == "one" and one.label.text == "First" and one.width == 120 and one.height == 30)
assert(one.label.width == 116, "a narrow box: just the name, within its width")
assert(one.label.font[2] == engine.Media.type.small, "a narrow box: the name in small type, on one line")
assert(one.point[4] == 10 and one.point[5] == 20 and not two.hidden)
local toolbar = env.AuroEngineLayoutToolbar
assert(toolbar and not toolbar.hidden and toolbar.title.text:find("drag to move", 1, true))
assert(toolbar.grid:GetText() == "Grid: off" and toolbar.snap:GetText() == "Snap: off")
local accent = engine.Skin.colors.accent
-- The two test frames partly overlap where they start, so both get the warning edge.
assert(select(2, engine.Skin:GetRoles(one)) == "warning" and toolbar.template == nil and one.template == nil)
assert(engine.Layout:GetOverlap(engine.Layout:GetEntry("Example:one")) == "Example: Second")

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
toolbar.snap:Click()
assert(saved.layout.snap and toolbar.snap:GetText() == "Snap: on" and toolbar.grid:GetText() == "Grid: on")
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
    if texture.point and texture.point[4] == 0 and texture.point[5] == 0 and texture.width < 1 then
        centre = texture
    end
end
assert(centre and centre.colorTexture[1] == accent[1] and centre.colorTexture[4] == 0.6)
-- ENG-97: the grid's opacity, 20% to 100%.
assert(gridFrame.opacity == 1)
assert(engine.Layout:SetOption("gridOpacity", 0.4) and gridFrame.opacity == 0.4)
assert(not engine.Layout:SetOption("gridOpacity", 0.1) and not engine.Layout:SetOption("gridOpacity", "x"))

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

-- Layouts: Aurochs by default; choosing one puts every frame in its place.
local Layout = engine.Layout
assert(Layout:GetActiveLayout() == "aurochs" and saved.layout.preset == "aurochs")
-- One query for the modules: Classic and Modern copy Blizzard's arrangement, in AuroUI's look.
assert(Layout:IsBlizzard() == false and Layout:IsBlizzard("aurochs") == false)
assert(Layout:IsBlizzard("classic") and Layout:IsBlizzard("modern"))
assert(Layout:IsBlizzard("retro") == false, "an unknown layout is not Blizzard's")
local heard = {}
engine:On("LayoutPresetChanged", function(name)
    heard[#heard + 1] = name .. ":" .. db.positions.two.x .. ":" .. tostring(Layout:IsBlizzard())
end)
db.positions.one.x, db.positions.two.x = 77, 77
assert(Layout:ApplyLayout("classic"))
assert(saved.layout.preset == "classic" and Layout:GetActiveLayout() == "classic")
-- Modules hear the change before their frames move, with the new layout in effect.
assert(heard[1] == "classic:77:true")
assert(Layout:IsBlizzard())
local second = db.positions.two
assert(second.point == "TOPLEFT" and second.relPoint == "TOPLEFT" and second.x == 4 and second.y == -4)
assert(db.positions.one.x == 10 and db.positions.one.y == 20 and db.positions.one.point == nil)
-- Reset returns frames to the active layout, not always to Aurochs.
second.x = 300
assert(Layout:Reset("Example") and second.x == 4)
-- A layout without its own place falls back to Aurochs.
env.SlashCmdList.AUROENGINE("layout Modern")
assert(Layout:GetActiveLayout() == "modern" and last() == "AuroUI: Blizzard Modern is now the layout.")
assert(second.x == -40 and second.y == 0 and second.point == nil and second.relPoint == nil)
local okBad, bad = Layout:ApplyLayout("retro")
assert(not okBad and bad:find("no layout named retro", 1, true) and Layout:GetActiveLayout() == "modern")
state.combat = true
local okCombat, combat = Layout:ApplyLayout("aurochs")
assert(not okCombat and combat:find("combat", 1, true) and Layout:GetActiveLayout() == "modern")
state.combat = false
assert(Layout:ApplyLayout("aurochs") and Layout:GetActiveLayout() == "aurochs" and second.x == -40)
assert(not Layout:IsBlizzard() and heard[#heard]:find(":false$"))
-- A module's own default: one position for every layout, or by layout falling back to Aurochs.
local single = { point = "TOP", x = 1, y = 2 }
assert(Layout:ResolveDefault(single, "classic") == single)
local byLayout = { aurochs = single, modern = { point = "LEFT", x = 3, y = 4 } }
assert(Layout:ResolveDefault(byLayout, "modern").x == 3 and Layout:ResolveDefault(byLayout, "classic") == single)
assert(Layout:ResolveDefault(byLayout) == single, "the active layout")
-- /auro layout with no name still opens the editor.
env.SlashCmdList.AUROENGINE("layout")
assert(Layout:IsUnlocked())
assert(Layout:SetUnlocked(false))

-- Skin: validation, class accent, listeners and failures.
local Skin = engine.Skin
assert(not Skin:Set("opacity", 0.2) and not Skin:Set("opacity", "1") and not Skin:Set("accent", "pink"))
assert(Skin:Set("accent", "class"))
assert(accent[1] == 0.25 and accent[2] == 0.78 and accent[3] == 0.92)
assert(toolbar.title.textColor[1] == 0.25)
-- Role accent: the assigned group role, else the specialization's; repaints when it changes.
env.UnitGroupRolesAssigned = function() return "NONE" end
env.C_SpecializationInfo = { GetSpecialization = function() return 2 end }
env.GetSpecializationRole = function() return "HEALER" end
assert(Skin:Set("accent", "role"))
assert(accent[1] == 0.45 and accent[2] == 0.85, "healer green")
env.UnitGroupRolesAssigned = function() return "TANK" end
fireAll("PLAYER_ROLES_ASSIGNED")
assert(accent[1] == 0.35 and accent[3] == 1, "tank blue after the role changes")
env.UnitGroupRolesAssigned, env.C_SpecializationInfo, env.GetSpecializationRole = nil, nil, nil
fireAll("PLAYER_ROLES_ASSIGNED")
assert(accent[1] == 1 and accent[2] == 0.82, "Blizzard's gold without a role")
assert(Skin:Set("accent", "class"))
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
assert(nav[1]:GetText() == "Overview" and nav[2]:GetText() == "Modules")
assert(nav[3].pageName == "Profiles" and nav[4].pageName == "Layout" and nav[5].pageName == "Appearance"
    and nav[6].pageName == "Example")
assert(engine.Skin:GetRoles(options) == "opaque")
engine:SelectOptionsPage("Appearance")
local page = options.page
assert(page.title.text == "Appearance")
local function rowNamed(label) return client.row(engine, page, label) end
local retryRow = rowNamed("Retry fonts")
assert(retryRow.setting.label == "Retry fonts" and not retryRow.control:IsEnabled())
local paletteRow, accentRow = rowNamed("Palette"), rowNamed("Accent")
assert(paletteRow.kind == "select" and paletteRow.control.label.text == "Plum")
-- Clicking the value opens the list; picking a row chooses it.
paletteRow.control:Click()
local list = engine.UI.choiceList
assert(list:IsShown() and list.owner == paletteRow.control)
local charcoal = client.find(list.rows, function(row) return row.choice and row.choice.value == "charcoal" end)
charcoal:Click()
assert(not list:IsShown() and Skin:Get("palette") == "charcoal")
assert(paletteRow.control.label.text == "Charcoal" and paletteRow.control.previous:IsEnabled())
paletteRow.control.previous:Click()
assert(Skin:Get("palette") == "aurochs" and paletteRow.control.label.text == "Aurochs (default)")
assert(not paletteRow.control.previous:IsEnabled(), "Aurochs comes first")
paletteRow.control.next:Click()
assert(Skin:Get("palette") == "charcoal")
paletteRow.control:Choose("plum")
assert(Skin:Get("palette") == "plum")
accentRow.control:Choose("gold")
assert(Skin:Get("accent") == "gold" and accentRow.control.label.text == "Gold (default)")
-- The font follows live, and the choice is saved in the profile.
local probe = engine.UI.Text(env.UIParent, "probe")
local fontRow = rowNamed("Font")
assert(probe.font[1]:find("FRIZQT"))
fontRow.control:Choose("Lato")
assert(saved.appearance.font == "Lato" and probe.font[1]:find("Lato%-Regular"))
assert(fontRow.control.label.text == "Lato")
local opacityRow = rowNamed("Surface opacity")
opacityRow.control:SetValue(0.6000001)
assert(Skin:Get("opacity") == 0.6 and opacityRow.value.text == "60%")

-- Confirmed buttons need a second click within three seconds.
local resetRow = rowNamed("Reset appearance")
resetRow.control:Click()
assert(resetRow.control.label.text == "Click again to confirm" and Skin:Get("palette") == "plum")
state.now = state.now + 4
runTimers()
assert(resetRow.control.label.text == "Reset appearance")
resetRow.control:Click()
state.now = state.now + 1
resetRow.control:Click()
assert(Skin:Get("palette") == "aurochs" and Skin:Get("opacity") == 1 and resetRow.control.label.text == "Reset appearance")
assert(saved.appearance.font == nil and probe.font[1]:find("FRIZQT"))

-- The Layout page lists a reset per owner and toggles the editor.
engine:SelectOptionsPage("Layout")
assert(page.title.text == "Layout")
client.openSection(engine, page, "Reset positions")
local labels = {}
for _, row in ipairs(page.rows) do
    if not row.hidden then labels[#labels + 1] = row.label and row.label.text or row.control:GetText() end
end
assert(labels[#labels] == "Reset Example" and labels[#labels - 1] == "Reset Boxes"
    and labels[#labels - 2] == "Reset all positions")
-- The Layouts section: the active layout cannot be chosen again; another one, confirmed, applies.
local aurochsRow = client.row(engine, page, "Use Aurochs")
assert(not aurochsRow.control:IsEnabled())
local classicRow = client.row(engine, page, "Use Blizzard Classic")
classicRow.control:Click()
state.now = state.now + 1
classicRow.control:Click()
assert(Layout:GetActiveLayout() == "classic" and options.status.text == "Blizzard Classic is now the layout.")
-- In combat the choice waits for combat to end instead of failing.
state.combat = true
local modernRow = client.row(engine, page, "Use Blizzard Modern")
modernRow.control:Click()
state.now = state.now + 1
modernRow.control:Click()
assert(Layout:GetActiveLayout() == "classic" and options.status.text == "1 change waits for combat to end.")
state.combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(Layout:GetActiveLayout() == "modern", "applied once combat ends")
assert(Layout:ApplyLayout("aurochs"))
client.openSection(engine, page, "Move mode")
page.rows[2].control:Click()
assert(engine.Layout:IsUnlocked())
assert(engine.Layout:SetUnlocked(false))

-- Every module page ends with Reset: its frame positions and all its
-- settings in the profile, each confirmed, both applied at once.
db.positions.one.x, db.shown = 99, false
engine:SelectOptionsPage("Example")
assert(page.rows[1].label.text == "Reset" and page.rows[2].kind == "note")
assert(page.rows[2].label.text:find("only Example in the profile 'Default'", 1, true))
local positionsRow = client.row(engine, page, "Reset positions")
positionsRow.control:Click()
state.now = state.now + 1
positionsRow.control:Click()
assert(db.positions.one.x == 10 and db.shown == false and options.status.text:find("default positions", 1, true))
local allRow = client.row(engine, page, "Reset all settings")
allRow.control:Click()
state.now = state.now + 1
allRow.control:Click()
assert(module.store.profile.shown == true and options.status.text == "Example settings restored to defaults.")

-- Search finds engine pages.
engine:SetOptionSearch("snap")
assert(page.title.text == "Layout" and page.rows[1].label.text == "Alignment")
engine:SetOptionSearch("")

-- An invalid saved appearance falls back without being overwritten, once.
saved.appearance.palette = "neon"
local before = #state.output
Skin:Apply()
Skin:Apply()
assert(Skin:Get("palette") == "aurochs" and saved.appearance.palette == "neon")
assert(#state.output == before + 1 and last():find("appearance is invalid", 1, true))
assert(#state.errors == 1)
-- M10: a panel's edge inset moves module frames anchored to that edge (not
-- centre positions, not stacked ones), and their movers with them.
local Layout = engine.Layout
local top = { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -4, y = -10 }
local bottom = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 20 }
local stacked = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 4, stack = true }
local _, topBefore = Layout:CentreOf(top, 10, 10)
local _, bottomBefore = Layout:CentreOf(bottom, 10, 10)
local _, stackBefore = Layout:CentreOf(stacked, 10, 10)
local _, centreBefore = Layout:CentreOf({ x = 0, y = 50 }, 10, 10)
db.positions.one = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 20 }
local count = applied
Layout:SetInset("Panel", "BOTTOM", 24)
assert(select(2, Layout:CentreOf(bottom, 10, 10)) == bottomBefore + 24, "bottom anchors clear a bottom panel")
assert(select(2, Layout:CentreOf(stacked, 10, 10)) == stackBefore + 24, "the stack fallback includes it once")
assert(select(2, Layout:CentreOf({ x = 0, y = 50 }, 10, 10)) == centreBefore, "centre positions stay")
assert(applied == count + 1, "the frame on that edge is placed again")
Layout:SetInset("Panel", "BOTTOM", nil)
Layout:SetInset("Panel", "TOP", 22)
assert(select(2, Layout:CentreOf(top, 10, 10)) == topBefore - 22, "top anchors clear a top panel")
assert(applied == count + 2, "the bottom frame moves back; a top inset does not move it")
Layout:SetInset("Panel", "TOP", nil)
local frame = env.CreateFrame("Frame")
Layout:SetInset("Panel", "BOTTOM", 30)
Layout:Place(frame, bottom)
assert(frame.point and frame.point[5] == 50, "Place lifts by the inset")
Layout:SetInset("Panel", "BOTTOM", nil)

-- Positions saved under older defaults move to the current ones once per profile, the first
-- time their owner registers (saved settings keep only what differs from the defaults, so
-- an old spot would mix with new fields). Every entry of that owner moves that session.
local function settle(owner, key, saved)
    Layout:Register(owner, key, { label = key, default = { point = "TOP", relPoint = "TOP", x = 1, y = -2 },
        get = function() return saved end, size = function() return 10, 10 end, apply = function() end })
end
local layoutSaved = engine.settings.layout
assert(layoutSaved.versions.Example == Layout.DEFAULTS_VERSION, "registered entries record the version")
layoutSaved.versions.Old = 1
engine.priorSessions = 3
local outputBefore = #state.output
local oldA, oldB = { x = 99, y = 99 }, { point = "LEFT", x = 5, y = 5, stack = true }
settle("Old", "a", oldA)
settle("Old", "b", oldB)
assert(oldA.point == "TOP" and oldA.x == 1 and oldA.y == -2 and oldB.point == "TOP" and oldB.stack == nil,
    "old spots take the new defaults")
assert(layoutSaved.versions.Old == Layout.DEFAULTS_VERSION)
assert(#state.output == outputBefore + 1 and last():find("default layout changed to Aurochs", 1, true), last())
layoutSaved.versions.Current = Layout.DEFAULTS_VERSION
local kept = { x = 7, y = 8 }
settle("Current", "c", kept)
assert(kept.x == 7 and kept.y == 8 and kept.point == nil, "current spots stay")
assert(#state.output == outputBefore + 1, "said once")
-- Boxes: eight flat panels per profile, each with its own place in every layout.
do
    local Boxes = engine.Boxes
    fireAll("PLAYER_REGEN_ENABLED")
    assert(Boxes.entries and #Boxes.entries == 8, "eight boxes registered")
    assert(engine.settings.layout.versions.Boxes == Layout.DEFAULTS_VERSION, "no default-layout notice for boxes")
    local rows, byLabel = engine:BuildLayoutSettings(), {}
    for _, row in ipairs(rows) do byLabel[row.label] = row end
    assert(byLabel.Boxes and byLabel.Boxes.type == "header" and byLabel["Show this box"], "a Boxes section")
    local resetAt, boxesAt
    for i, row in ipairs(rows) do
        if row.label == "Reset positions" then resetAt = i elseif row.label == "Boxes" then boxesAt = i end
    end
    assert(boxesAt < resetAt, "before Reset positions")
    assert(byLabel["Reset this box"].confirm and byLabel["Reset all boxes"].confirm, "resets ask first")
    -- Box 1 out of the box: on, behind Blizzard's bars in Classic and Modern only.
    assert(Layout:GetActiveLayout() == "aurochs")
    local backdrop = Boxes:Get(1)
    assert(backdrop.enabled and backdrop.layouts == "blizzard" and backdrop.width == 1200 and backdrop.height == 128)
    assert(not Boxes.entries[1].spec.isActive() and not Boxes.frames[1]:IsShown(), "not in Aurochs")
    assert(backdrop.fit == "bottom" and backdrop.margin == 4)
    -- With no bottom bars loaded there is nothing to back: hidden.
    assert(Layout:ApplyLayout("classic") and not (Boxes.frames[1] and Boxes.frames[1]:IsShown()))
    -- Stand-ins for bar 1 and the micro menu (its holder 2 larger all round).
    local barSpot = { point = "BOTTOMRIGHT", relPoint = "BOTTOM", x = -39, y = 2 }
    local microSpot = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = -37, y = 0 }
    local microShown = true
    Layout:Register("AuroBars", "bar1", { label = "Bar 1", default = { x = 0, y = 0, point = "BOTTOMRIGHT",
        relPoint = "BOTTOM" }, get = function() return barSpot end, size = function() return 456, 36 end,
        apply = function() end })
    Layout:Register("AuroBars", "micro", { label = "Micro menu", default = { point = "BOTTOMLEFT",
        relPoint = "BOTTOM", x = -37, y = 0 }, get = function() return microSpot end,
        size = function() return 304, 40 end, inset = 2, isActive = function() return microShown end,
        apply = function() end })
    barSpot.x, barSpot.y = -39, 2
    for _, name in ipairs({ "classic", "modern" }) do
        assert(Layout:ApplyLayout(name))
        barSpot.x, barSpot.y, barSpot.point, barSpot.relPoint = -39, 2, "BOTTOMRIGHT", "BOTTOM"
        Boxes.FollowFits()
        local box = Boxes.frames[1]
        assert(box:IsShown() and not Boxes.entries[1].spec.isActive(), name .. " shows the backdrop, without a mover")
        assert(engine.Theme:GetEdge(box) and engine.Theme:GetEdge(box):IsShown(), "a bordered box: the iron rim")
        -- Bar 1 from -495 to -39, the micro menu's buttons from -35 to 265, both 2 to 38 up; 4 to spare.
        assert(box.width == 768 and box.height == 44, name .. " " .. box.width .. "x" .. box.height)
        assert(box.points[1][1] == "CENTER" and box.points[1][4] == -115 and box.points[1][5] == -280)
    end
    -- It follows: the micro menu hides, bar 1 moves.
    microShown = false
    barSpot.x = -9
    Boxes.FollowFits()
    assert(Boxes.frames[1].width == 464 and Boxes.frames[1].points[1][4] == -237, "follows its frames")
    microShown = true
    -- Fit around Nothing gives the box its own size and place back.
    byLabel["Fit around"].set("none")
    assert(Boxes.frames[1].width == 1200 and Boxes.entries[1].spec.isActive() and not byLabel["Box width"].disabled())
    local choices = byLabel["Fit around"].choices()
    local hasGroup, hasMicro
    for _, choice in ipairs(choices) do
        hasGroup = hasGroup or choice.value == "bottom"
        hasMicro = hasMicro or choice.value == "AuroBars:micro"
    end
    assert(hasGroup and hasMicro, "the group and every frame are choices")
    byLabel["Fit around"].set("bottom")
    assert(byLabel["Box width"].disabled() and byLabel["Reset this box's place"].disabled())
    assert(Layout:ApplyLayout("aurochs") and not Boxes.frames[1]:IsShown())
    -- Box 2, from off.
    assert(Boxes.frames[2] == nil and not Boxes.entries[2].spec.isActive(), "a box that is off has no frame or mover")
    byLabel.Box.set(2)
    byLabel["Show this box"].set(true)
    local frame = Boxes.frames[2]
    assert(frame and frame:IsShown() and frame.width == 240 and frame.height == 60 and Boxes.entries[2].spec.isActive())
    assert(frame.points[1][1] == "CENTER" and frame.points[1][5] == 80, "near the screen's centre")
    byLabel["Box name"].set("Bars")
    assert(Boxes.entries[2].spec.label == "Box 2: Bars")
    byLabel["Box color"].set("custom")
    byLabel["Box custom color"].set({ 0.2, 0.4, 0.6 })
    local fill = frame.fill.colorTexture
    assert(frame.fill:IsShown() and fill[1] == 0.2 and fill[3] == 0.6 and math.abs(fill[4] - 0.7) < 1e-9)
    -- Shown in combat only.
    byLabel["Show box"].set("combat")
    assert(not frame:IsShown())
    state.combat = true
    fireAll("PLAYER_REGEN_DISABLED")
    assert(frame:IsShown(), "shown in combat")
    state.combat = false
    fireAll("PLAYER_REGEN_ENABLED")
    assert(not frame:IsShown())
    byLabel["Show box"].set("always")
    -- While unlocked, each change reaches the mover at once.
    do
        local refresh, calls = Layout.Refresh, 0
        Layout.Refresh = function(...) calls = calls + 1; return refresh(...) end
        for i, step in ipairs({ { "Box name", "Bars" }, { "Fit around", "bottom" }, { "Fit around", "none" },
            { "Show this box", false }, { "Show this box", true } }) do
            byLabel[step[1]].set(step[2])
            assert(calls == i, step[1] .. " refreshes the movers")
        end
        Layout.Refresh = refresh
    end
    -- Only in one kind of layout.
    byLabel["Show in layouts"].set("blizzard")
    assert(not frame:IsShown() and not Boxes.entries[2].spec.isActive())
    byLabel["Show in layouts"].set("all")
    -- Its own place per layout; choosing a layout and Reset all positions keep it.
    local aurochs = Boxes:Position(2)
    aurochs.x = 55
    assert(Layout:ApplyLayout("classic"))
    assert(Boxes:Position(2).x == 0 and Boxes:Position(2) ~= aurochs, "Classic has its own place")
    Boxes:Position(1).x = 30
    assert(Layout:ApplyLayout("aurochs") and Boxes:Position(2).x == 55, "Aurochs' place kept")
    assert(Layout:Reset() and Boxes:Position(2).x == 55, "Reset all positions leaves boxes")
    assert(Layout:Reset("Boxes") and Boxes:Position(2).x == 0, "Reset Boxes moves them")
    -- Damaged settings are repaired.
    engine.settings.boxes[3] = { width = -5, color = "plaid", show = 4, layouts = "mars" }
    local repaired = Boxes:Get(3)
    assert(repaired.width == 240 and repaired.color == "surface" and repaired.show == "always"
        and repaired.layouts == "all" and repaired.enabled == false)
    -- Out-of-box states come back: one box, then every box.
    byLabel["Reset this box"].action()
    assert(not Boxes:Get(2).enabled and Boxes:Get(2).name == "" and not frame:IsShown())
    Boxes:Get(1).enabled, Boxes:Get(1).width = false, 300
    byLabel["Reset all boxes"].action()
    assert(Boxes:Get(1).enabled and Boxes:Get(1).width == 1200 and Boxes:Get(3).width == 240)
    assert(Layout:ApplyLayout("classic") and Boxes:Position(1).x == -5, "box 1's Classic place back too")
    assert(Layout:ApplyLayout("aurochs"))
    -- A profile from before box 1's backdrop (an untouched, off box 1) takes it; a changed one stays.
    engine.settings.boxesVersion = nil
    engine.settings.boxes = { { enabled = false, name = "", width = 240, height = 60 } }
    assert(Boxes:Get(1).enabled and Boxes:Get(1).width == 1200, "upgraded")
    engine.settings.boxesVersion = nil
    engine.settings.boxes = { { enabled = true, name = "Mine", width = 500, height = 60 } }
    assert(Boxes:Get(1).name == "Mine" and Boxes:Get(1).width == 500, "kept")
    assert(Boxes:Get(1).fit == "none", "a changed box 1 is not fitted")
    engine.settings.boxesVersion = 2
    engine.settings.boxes = { { enabled = true, name = "Bar backdrop", width = 1200, height = 128 }, { enabled = true } }
    assert(Boxes:Get(1).fit == "bottom" and Boxes:Get(2).fit == "none", "version 2's backdrop fits the bars")
    assert(Boxes:ResetAll())
end
print("AuroEngine: layout editor, skin, settings pages and commands passed")

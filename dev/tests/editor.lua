-- M4c: the layout editor's alignment with nearby frames and guide lines,
-- selection, arrow-key nudging, typed offsets, size readout, overlap warnings,
-- undo and revert.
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
local state = { combat = false, now = 10, output = {}, errors = {}, timers = {}, shift = false, control = false }
env.InCombatLockdown = function() return state.combat end
env.GetTime = function() return state.now end
env.C_Timer = { After = function(delay, fn) state.timers[#state.timers + 1] = { at = state.now + delay, fn = fn } end }
env.print = function(message) state.output[#state.output + 1] = message end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.IsShiftKeyDown = function() return state.shift end
env.IsControlKeyDown = function() return state.control end
local function last() return state.output[#state.output] or "" end
local function advance(seconds)
    state.now = state.now + seconds
    local due = state.timers
    state.timers = {}
    for _, timer in ipairs(due) do
        if timer.at <= state.now then timer.fn() else state.timers[#state.timers + 1] = timer end
    end
end

-- Every frame, so movers can be found; buttons record keyboard capture.
local frames = {}
client.install(env, { onCreate = function(frame, kind)
    frames[#frames + 1] = frame
    if kind == "Button" then
        frame.EnableKeyboard = function(self, value) self.keyboard = value end
        frame.SetPropagateKeyboardInput = function(self, value) self.propagate = value end
    end
end })
local engine = {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    local chunk
    if setfenv then
        chunk = assert(loadfile("AuroEngine/" .. file .. ".lua"))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile("AuroEngine/" .. file .. ".lua", "t", env))
    end
    chunk("AuroEngine", engine)
end
local Layout = engine.Layout

-- Three frames: a wide bar at the bottom, a box on the right, a tag on the left.
local db
local applied = {}
local module = engine:RegisterModule("Example", {
    defaults = { positions = { bar = { x = 0, y = -200 }, box = { x = 300, y = 100 }, tag = { x = -300, y = 100 } } },
    setup = function(settings)
        db = settings
        -- The example's saved spots differ from its defaults on purpose: mark them current,
        -- so they are not moved as positions saved under older defaults would be.
        engine.settings.layout.versions.Example = Layout.DEFAULTS_VERSION
        local sizes = { bar = { 200, 40 }, box = { 100, 100 }, tag = { 60, 20 } }
        for _, name in ipairs({ "bar", "box", "tag" }) do
            Layout:Register("Example", name, {
                label = name:sub(1, 1):upper() .. name:sub(2),
                default = { x = 0, y = 0 },
                get = function() return db.positions[name] end,
                size = function() return sizes[name][1], sizes[name][2] end,
                apply = function() applied[name] = (applied[name] or 0) + 1 end,
            })
        end
    end,
})
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
assert(module.status == "ready" and #state.errors == 0, state.errors[1])
local saved = engine.settings.layout
assert(saved.align == true, "aligning is on by default")

assert(Layout:SetUnlocked(true))
local toolbar = env.AuroEngineLayoutToolbar
local function moverFor(key)
    for _, frame in ipairs(frames) do
        if frame.entry and frame.entry.key == key then return frame end
    end
end
local bar, box, tag = moverFor("bar"), moverFor("box"), moverFor("tag")
local positions = db.positions
local function border(mover) return select(2, engine.Skin:GetRoles(mover)) end
local function info() return toolbar.info:GetText() end
-- A drag as the player does it: pick up, move the centre (screen units), drop.
local function drag(mover, x, y, preview)
    mover.scripts.OnDragStart(mover)
    mover.centerX, mover.centerY = 500 + x, 300 + y
    if preview then mover.scripts.OnUpdate(mover, 0.1) end
    mover.scripts.OnDragStop(mover)
end

assert(bar and box and tag and border(bar) == "accent" and border(box) == "accent", "nothing overlaps yet")
assert(toolbar.align:GetText() == "Align: on" and not toolbar.undo:IsEnabled() and not toolbar.revert:IsEnabled())
assert(info():find("Click a frame to select it", 1, true))
assert(not bar.size:IsShown(), "sizes show only for the selected or hovered frame")

-- Alignment ----------------------------------------------------------------------
-- The box, dropped 5 units off the bar's right edge and centre, meets both.
drag(box, 155, -195)
assert(positions.box.x == 150 and positions.box.y == -200, positions.box.x .. "," .. positions.box.y)
assert(box.point[4] == 150 and box.point[5] == -200 and applied.box == 1)
local guides = Layout.guides
assert(guides and guides:IsShown() and guides.vertical:IsShown() and guides.horizontal:IsShown())
assert(guides.vertical.point[4] == 100, "the guide marks the bar's right edge")
assert(guides.horizontal.point[5] == -200)
assert(info():find("Example: Box  x 150  y -200  -  aligned with Example: Bar", 1, true), info())
advance(2)
assert(not guides:IsShown(), "guides fade after a drop")
-- Screen edges and centre count too.
drag(tag, -465, 3)
assert(positions.tag.x == -470 and positions.tag.y == 0, "left edge flush with the screen, centred vertically")
assert(info():find("aligned with the screen", 1, true))
-- Out of reach: nothing moves.
drag(tag, -300, 100)
assert(positions.tag.x == -300 and positions.tag.y == 100 and not info():find("aligned", 1, true))
-- While dragging, the guides follow and stay up.
box.scripts.OnDragStart(box)
box.centerX, box.centerY = 500 + 6, 300 - 140
box.scripts.OnUpdate(box, 0.1)
assert(guides:IsShown() and guides.vertical.point[4] == 0 and guides.token ~= nil)
advance(5)
assert(guides:IsShown(), "held while dragging")
box.centerX, box.centerY = 500 + 155, 300 - 195
box.scripts.OnDragStop(box)
-- Align off, or snapping on, leaves the drop where it lands.
toolbar.align:Click()
assert(saved.align == false and toolbar.align:GetText() == "Align: off")
drag(box, 155, -195)
assert(positions.box.x == 155 and positions.box.y == -195)
toolbar.align:Click()
toolbar.snap:Click()
assert(not toolbar.align:IsEnabled(), "grid snapping replaces alignment")
drag(box, 155, -195)
assert(positions.box.x == 160 and positions.box.y == -192)
toolbar.snap:Click()

-- Overlaps -------------------------------------------------------------------------
-- The box at (160, -192) is 110..210 by -242..-142; the bar is -100..100 by -220..-180.
assert(Layout:GetOverlap(Layout:GetEntry("Example:box")) == nil and border(box) == "text", "touching is not overlapping")
drag(box, 120, -190)
assert(positions.box.x == 120 and border(box) == "warning" and border(bar) == "warning")
assert(Layout:GetOverlap(Layout:GetEntry("Example:box")) == "Example: Bar")
assert(info():find("overlaps Example: Bar", 1, true))
-- A frame wholly inside another is allowed.
drag(tag, 0, -200)
assert(positions.tag.x == 0 and positions.tag.y == -200)
assert(Layout:GetOverlap(Layout:GetEntry("Example:tag")) == nil)
drag(box, 300, 100)
drag(tag, -300, 100)
assert(not Layout:GetOverlap(Layout:GetEntry("Example:box")) and border(bar) == "accent")

-- Selection, nudging and typed offsets -----------------------------------------------
box.scripts.OnClick(box, "LeftButton")
assert(Layout:GetSelected() == Layout:GetEntry("Example:box") and box.keyboard == true and border(box) == "text")
assert(box.size:IsShown() and box.size:GetText() == "100 x 100")
bar.scripts.OnClick(bar, "LeftButton")
assert(box.keyboard == false and bar.keyboard == true, "only the selected frame takes keys")
assert(not box.size:IsShown() and bar.size:GetText() == "200 x 40")
-- Arrow keys move 1, Shift 10, a grid step while snapping; other keys reach the game.
bar.scripts.OnKeyDown(bar, "UP")
assert(positions.bar.y == -199 and bar.propagate == false)
state.shift = true
bar.scripts.OnKeyDown(bar, "LEFT")
assert(positions.bar.x == -10)
state.shift = false
saved.snap = true
bar.scripts.OnKeyDown(bar, "RIGHT")
assert(positions.bar.x == 22, "one 32-unit grid step")
saved.snap = false
bar.scripts.OnKeyDown(bar, "ESCAPE")
assert(bar.propagate == true and positions.bar.x == 22)
bar.scripts.OnKeyDown(bar, "W")
assert(bar.propagate == true and positions.bar.y == -199)
-- Hovering another frame makes it the one the keys and toolbar act on.
tag.scripts.OnEnter(tag)
assert(tag.size:IsShown() and info():find("Example: Tag", 1, true))
bar.scripts.OnKeyDown(bar, "DOWN")
assert(positions.tag.y == 99 and positions.bar.y == -199)
tag.scripts.OnLeave(tag)
assert(not tag.size:IsShown() and info():find("Example: Bar", 1, true))
-- Typed offsets.
assert(toolbar.x:GetText() == "22" and toolbar.y:GetText() == "-199")
toolbar.x:SetText("123.4")
toolbar.x.scripts.OnEnterPressed(toolbar.x)
assert(positions.bar.x == 123 and toolbar.x:GetText() == "123")
toolbar.y:SetText("abc")
toolbar.y.scripts.OnEnterPressed(toolbar.y)
assert(positions.bar.y == -199 and last():find("Enter a number from -300 to 300", 1, true))
toolbar.x:SetText("9999")
toolbar.x.scripts.OnEnterPressed(toolbar.x)
assert(positions.bar.x == 123 and last():find("-500 to 500", 1, true))
assert(not Layout:SetOffset(nil, "x", 10), "nothing selected")

-- Undo and revert --------------------------------------------------------------------
-- Session so far: bar moved 4 times by keys and once typed; box and tag moved by drags.
assert(toolbar.undo:IsEnabled() and toolbar.revert:IsEnabled())
state.control = true
bar.scripts.OnKeyDown(bar, "Z")
state.control = false
assert(positions.bar.x == 22 and bar.propagate == false, "Ctrl+Z undoes the typed offset")
toolbar.undo:Click()
assert(positions.tag.y == 100, "undo follows the order of moves, across frames")
toolbar.undo:Click()
assert(positions.bar.x == -10)
-- Right-click returns one frame to where it stood when the editor opened.
bar.scripts.OnClick(bar, "RightButton")
assert(positions.bar.x == 0 and positions.bar.y == -200)
-- Revert returns the rest.
drag(tag, 50, 50)
assert(toolbar.revert:IsEnabled())
toolbar.revert:Click()
assert(positions.box.x == 300 and positions.box.y == 100 and positions.tag.x == -300 and positions.tag.y == 100)
assert(not toolbar.undo:IsEnabled() and not toolbar.revert:IsEnabled() and not Layout:Undo())
-- At most 50 steps are kept.
bar.scripts.OnClick(bar, "LeftButton")
for _ = 1, 55 do bar.scripts.OnKeyDown(bar, "UP") end
assert(positions.bar.y == -145)
local undone = 0
while Layout:Undo() do undone = undone + 1 end
assert(undone == 50 and positions.bar.y == -195)
-- Locking, resetting or switching profiles ends the session's history.
bar.scripts.OnKeyDown(bar, "UP")
assert(Layout:CanUndo())
assert(Layout:SetUnlocked(false) and Layout:SetUnlocked(true))
assert(not Layout:CanUndo() and not Layout:HasSessionMoves() and Layout:GetSelected() == nil)
assert(bar.keyboard == false)
drag(box, 10, 10)
engine:Fire("ProfileChanged", "Other")
assert(not Layout:CanUndo())
drag(box, 20, 20)
Layout:Reset("Example")
assert(not Layout:CanUndo() and positions.box.x == 0)

-- Combat closes the editor and its history; nothing captures keys after.
bar.scripts.OnClick(bar, "LeftButton")
bar.scripts.OnKeyDown(bar, "UP")
state.combat = true
for _, frame in ipairs(frames) do
    if frame.events.PLAYER_REGEN_DISABLED and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, "PLAYER_REGEN_DISABLED") end
end
assert(not Layout:IsUnlocked() and not Layout:CanUndo() and bar.keyboard == false)
assert(not Layout:Nudge(Layout:GetEntry("Example:bar"), 0, 1), "no nudging while locked")
state.combat = false
assert(#state.errors == 0, state.errors[1])

print("AuroEngine: layout alignment, guides, nudging, typed offsets, overlaps, undo and revert passed")

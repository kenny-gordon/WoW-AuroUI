-- Shared layout editor. Modules register their movable frames here; the
-- engine owns movers, the alignment grid and resets, while each module keeps
-- its positions in its own profile settings and repositions its own frames.
--
-- A saved position is a centre offset {x, y} from UIParent's centre, or an
-- anchored one {point, relPoint, x, y, stack}: the frame's point sits at
-- UIParent's relPoint plus the offset, so a frame near a screen edge stays
-- near it on any screen shape. With stack, a bottom anchor is measured from
-- the top of the bottom action stack (Shared.lua) instead of the screen
-- bottom, so the frame follows the action bars' height. Without stack, a
-- position anchored to the top or bottom edge moves by that edge's inset
-- (the strip a panel reserves, Shared.lua), so it stays clear of the panel.
--
-- The editor works on frame centres (UIParent units from its centre), so
-- selection, alignment, nudging, overlaps and undo are arithmetic on one
-- rectangle per mover; saving converts back to the entry's own anchor.
-- History lasts one editing session.
local _, engine = ...
local Layout = {}
engine.Layout = Layout

local entries, order = {}, {}
local movers = {}
local unlocked = false
local toolbar, grid, guides
local events = CreateFrame("Frame")

local ALIGN_DISTANCE = 8
-- The stack top when no module reports one: about three rows of action
-- buttons above the screen bottom.
local STACK_FALLBACK = 160
local POINTS = { CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true }
local HISTORY_LIMIT = 50
local NUDGE_KEYS = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }

local history, sessionStart = {}, {} -- { entry, before }; entry id -> position when the session began
local selected, hovered, lastAligned
local overlapping = {}               -- entry id -> label of a frame it partly covers

local function settings()
    return engine.settings and engine.settings.layout
end

local function gridSize()
    local saved = settings()
    local size = saved and saved.gridSize
    if type(size) == "number" and size >= 8 and size <= 64 then return size end
    return 32
end

-- ENG-97: how strongly the grid is drawn, 0.2 to 1.
local function gridOpacity()
    local saved = settings()
    local opacity = saved and saved.gridOpacity
    if type(opacity) == "number" and opacity >= 0.2 and opacity <= 1 then return opacity end
    return 1
end

local function aligning()
    local saved = settings()
    return saved and saved.align ~= false and not saved.snap
end

local function isActive(entry)
    return entry.spec.isActive == nil or entry.spec.isActive()
end

local function applyEntry(entry)
    engine:Fire("LayoutChanged", entry.owner, entry.key)
    return engine:WhenSafe("Layout:" .. entry.id, entry.spec.apply)
end

local function label(entry)
    return engine:ModuleTitle(entry.owner) .. ": " .. entry.spec.label
end

local function key(down)
    return type(down) == "function" and down() and true or false
end

-- Anchors ---------------------------------------------------------------------------

local function horizontal(point) return point:find("LEFT") and -1 or point:find("RIGHT") and 1 or 0 end
local function vertical(point) return point:find("BOTTOM") and -1 or point:find("TOP") and 1 or 0 end

-- The top of the bottom action stack, in UIParent units from the screen bottom.
function Layout:StackTop()
    local top = self.GetBottomStack and self:GetBottomStack()
    if top then return top end
    return STACK_FALLBACK + (self.GetInset and self:GetInset("BOTTOM") or 0)
end

local function inset(edge)
    return Layout.GetInset and Layout:GetInset(edge) or 0
end

-- How far a position's y moves: the stack for a stacked bottom anchor,
-- else the inset of the screen edge it is anchored to.
local function lift(position)
    local relative = position.relPoint or position.point
    if not relative then return 0 end
    local side = vertical(relative)
    if position.stack and side < 0 then return Layout:StackTop() end
    if side < 0 then return inset("BOTTOM") end
    if side > 0 then return -inset("TOP") end
    return 0
end

local function round(value)
    return math.floor(value * 1000 + 0.5) / 1000
end

-- The centre of a width x height frame at position, as an offset from UIParent's centre.
function Layout:CentreOf(position, width, height)
    if not position.point then return position.x, position.y end
    local relative = position.relPoint or position.point
    local x = horizontal(relative) * UIParent:GetWidth() / 2 + position.x - horizontal(position.point) * width / 2
    local y = vertical(relative) * UIParent:GetHeight() / 2 + lift(position) + position.y
        - vertical(position.point) * height / 2
    return x, y
end

-- The offsets that put the centre of a width x height frame at (x, y) under position's anchor.
function Layout:OffsetsFor(position, x, y, width, height)
    if not position.point then return x, y end
    local cx, cy = self:CentreOf({ point = position.point, relPoint = position.relPoint, stack = position.stack,
        x = 0, y = 0 }, width, height)
    return round(x - cx), round(y - cy)
end

function Layout:Place(frame, position)
    frame:ClearAllPoints()
    if position.point then
        frame:SetPoint(position.point, UIParent, position.relPoint or position.point, position.x,
            position.y + lift(position))
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", position.x, position.y)
    end
end

local function validPosition(position)
    return type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
        and (position.point == nil or POINTS[position.point] == true)
        and (position.relPoint == nil or (position.point ~= nil and POINTS[position.relPoint] == true))
        and (position.stack == nil or type(position.stack) == "boolean")
end
Layout.IsValidPosition = function(_, position) return validPosition(position) end

-- Layouts ---------------------------------------------------------------------------
-- AuroUI ships three layouts: Aurochs, the
-- default, and Blizzard's Classic and Modern presets. A layout is data: each
-- entry's default names its place in every layout, and choosing a layout puts
-- every frame there. Nothing is measured from the screen.

-- blizzard: the layout copies Blizzard's arrangement (places, sizes and
-- scales: unit frames, bar shapes, bag bar and micro menu). Every layout
-- draws AuroUI's own look; none draws Blizzard's art.
Layout.LAYOUTS = {
    { value = "aurochs", label = "Aurochs" },
    { value = "classic", label = "Blizzard Classic", blizzard = true },
    { value = "modern", label = "Blizzard Modern", blizzard = true },
}
local layoutNames, blizzardLayouts = {}, {}
for _, layout in ipairs(Layout.LAYOUTS) do
    layoutNames[layout.value] = layout.label
    blizzardLayouts[layout.value] = layout.blizzard or false
end

-- A default is one position for every layout, or a table of positions by
-- layout name. Aurochs is required there; a layout without its own falls back
-- to Aurochs.
local function validDefault(default)
    if validPosition(default) then return true end
    if type(default) ~= "table" or not validPosition(default.aurochs) then return false end
    for name, position in pairs(default) do
        if not layoutNames[name] or not validPosition(position) then return false end
    end
    return true
end

function Layout:GetActiveLayout()
    local saved = settings()
    local name = saved and saved.preset
    return layoutNames[name] and name or "aurochs"
end

function Layout:GetLayoutLabel(name)
    return layoutNames[name or self:GetActiveLayout()]
end

-- True when a layout (the active one by default) copies Blizzard's
-- arrangement: Blizzard's sizes and scales, in AuroUI's look. Modules read
-- this rather than testing layout names, and re-lay on LayoutPresetChanged.
function Layout:IsBlizzard(name)
    return blizzardLayouts[name or self:GetActiveLayout()] or false
end

-- A default's position in a layout (the active one by default). Modules that
-- keep their own defaults use this too, so they agree with the editor.
function Layout:ResolveDefault(default, name)
    if validPosition(default) then return default end
    return default[name or self:GetActiveLayout()] or default.aurochs
end

-- An entry's default position in a layout (the active one by default).
function Layout:GetDefault(entry, name)
    return self:ResolveDefault(entry.spec.default, name)
end

-- The version of the default positions. Saved settings keep only what differs
-- from the defaults, so a position saved under older defaults would mix its
-- saved fields with the new ones. Raise this when a release changes a default's
-- anchor point: every module's frames, moved ones too, then go to the new
-- defaults once per profile, the first time the module registers them. New
-- offsets alone need no raise: frames nobody moved follow them anyway. 2: Aurochs (L2);
-- 3: the focus and its target no longer lift for aura rows.
Layout.DEFAULTS_VERSION = 3
local migrating = {} -- owner -> true while its entries move to new defaults this session
local announced = false

local function settleDefaults(entry)
    local saved = settings()
    if not saved or type(saved.versions) ~= "table" then return end
    local owner = entry.owner
    if not migrating[owner] and (tonumber(saved.versions[owner]) or 1) >= Layout.DEFAULTS_VERSION then return end
    migrating[owner] = true
    saved.versions[owner] = Layout.DEFAULTS_VERSION
    local position = entry.spec.get()
    if type(position) ~= "table" then return end
    local default = Layout:GetDefault(entry)
    position.point, position.relPoint, position.stack = default.point, default.relPoint, default.stack
    position.x, position.y = default.x, default.y
    -- Said once, and only to someone who played with AuroUI before: a first
    -- session starts on the new defaults anyway.
    if not announced and (engine.priorSessions or 0) > 0 then
        announced = true
        print("AuroUI: the default layout changed to Aurochs and this profile's frames moved to it. "
            .. "/auro layout classic or modern picks another.")
    end
end

-- spec: label, get() -> the saved position table (see the top of this file),
-- default (a position, or positions by layout; see validDefault), size() ->
-- width, height, apply() to reposition the module's frame, optional isActive()
-- -> whether a mover is shown, optional isOpen() -> whether a window that
-- opens and closes is on screen (the overlap self-check skips closed ones).
function Layout:Register(owner, key, spec)
    assert(type(owner) == "string" and owner ~= "", "AuroEngine: a layout owner is required.")
    assert(type(key) == "string" and key:match("^[%w_]+$"), "AuroEngine: layout keys must be identifiers.")
    local id = owner .. ":" .. key
    assert(not entries[id], "AuroEngine: layout entry already registered: " .. id)
    assert(type(spec) == "table" and type(spec.label) == "string" and spec.label ~= "",
        "AuroEngine: layout entries require a label.")
    assert(type(spec.get) == "function" and type(spec.size) == "function" and type(spec.apply) == "function",
        "AuroEngine: layout entries require get, size and apply functions.")
    assert(spec.isActive == nil or type(spec.isActive) == "function",
        "AuroEngine: layout isActive must be a function.")
    assert(spec.isOpen == nil or type(spec.isOpen) == "function",
        "AuroEngine: layout isOpen must be a function.")
    assert(validDefault(spec.default),
        "AuroEngine: layout entries require a default position, or positions by layout with Aurochs.")
    local entry = { owner = owner, key = key, id = id, spec = spec }
    entries[id] = entry
    order[#order + 1] = entry
    settleDefaults(entry)
    if unlocked then self:Refresh() end
    return entry
end

function Layout:GetOwners()
    local seen, owners = {}, {}
    for _, entry in ipairs(order) do
        if not seen[entry.owner] then
            seen[entry.owner] = true
            owners[#owners + 1] = entry.owner
        end
    end
    table.sort(owners)
    return owners
end

function Layout:IsUnlocked()
    return unlocked
end

function Layout:GetEntry(id)
    return entries[id]
end

-- The owner's entries in registration order (for the bug report's checks).
function Layout:GetEntries(owner)
    local list = {}
    for _, entry in ipairs(order) do
        if entries[entry.id] == entry and entry.owner == owner then list[#list + 1] = entry end
    end
    return list
end

-- Geometry -----------------------------------------------------------------------

local function sizeOf(entry)
    local width, height = entry.spec.size()
    return engine.SafeNumber(width, 0), engine.SafeNumber(height, 0)
end

-- An entry's centre now, as {x, y} from UIParent's centre.
local function centre(entry)
    local width, height = sizeOf(entry)
    local x, y = Layout:CentreOf(entry.spec.get(), width, height)
    return { x = x, y = y }
end

-- Left, centre and right (x) and bottom, centre and top (y) of an entry's
-- mover at position, in centre offsets.
local function bounds(entry, position)
    local width, height = sizeOf(entry)
    local x, y = position.x, position.y
    return { x - width / 2, x, x + width / 2 }, { y - height / 2, y, y + height / 2 }
end

local function visibleEntries()
    local list = {}
    for _, entry in ipairs(order) do
        local mover = movers[entry.id]
        if mover and mover:IsShown() then list[#list + 1] = entry end
    end
    return list
end

-- Edges meet edges (flush or side by side) and centres meet centres.
local function closest(best, mine, theirs, name)
    for i = 1, 3 do
        for j = 1, 3 do
            if (i == 2) == (j == 2) then
                local delta = theirs[j] - mine[i]
                if math.abs(delta) <= ALIGN_DISTANCE and (not best or math.abs(delta) < math.abs(best.delta)) then
                    best = { delta = delta, label = name, at = theirs[j] }
                end
            end
        end
    end
    return best
end

-- The nearest edge or centre within reach on each axis for entry at position.
function Layout:FindAlignment(entry, position)
    if not aligning() then return nil end
    local xs, ys = bounds(entry, position)
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local bestX = closest(nil, xs, { -width / 2, 0, width / 2 }, "the screen")
    local bestY = closest(nil, ys, { -height / 2, 0, height / 2 }, "the screen")
    for _, other in ipairs(visibleEntries()) do
        if other ~= entry then
            local ox, oy = bounds(other, centre(other))
            bestX = closest(bestX, xs, ox, label(other))
            bestY = closest(bestY, ys, oy, label(other))
        end
    end
    return bestX, bestY
end

local function partlyCovers(a, b)
    local ax, ay = bounds(a, centre(a))
    local bx, by = bounds(b, centre(b))
    local w = math.min(ax[3], bx[3]) - math.max(ax[1], bx[1])
    local h = math.min(ay[3], by[3]) - math.max(ay[1], by[1])
    if w <= 1 or h <= 1 then return false end
    local inside = (ax[1] >= bx[1] and ax[3] <= bx[3] and ay[1] >= by[1] and ay[3] <= by[3])
        or (bx[1] >= ax[1] and bx[3] <= ax[3] and by[1] >= ay[1] and by[3] <= ay[3])
    return not inside
end

local function refreshOverlaps()
    overlapping = {}
    local list = visibleEntries()
    for i = 1, #list do
        for j = i + 1, #list do
            local a, b = list[i], list[j]
            if partlyCovers(a, b) then
                overlapping[a.id] = overlapping[a.id] or label(b)
                overlapping[b.id] = overlapping[b.id] or label(a)
            end
        end
    end
end

function Layout:GetOverlap(entry)
    return entry and overlapping[entry.id]
end

-- Guide lines ----------------------------------------------------------------------

local function guideLine(parent)
    local texture = parent:CreateTexture(nil, "OVERLAY")
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
    engine.Skin:Texture(texture, "accent", 0.9)
    texture:Hide()
    return texture
end

-- Lines at the x and y a frame aligns to: held while dragging, briefly after a drop.
function Layout:ShowGuides(x, y, hold)
    if not guides then
        guides = CreateFrame("Frame", nil, UIParent)
        guides:SetAllPoints(UIParent)
        guides:SetFrameStrata("FULLSCREEN")
        guides:EnableMouse(false)
        guides.vertical, guides.horizontal = guideLine(guides), guideLine(guides)
        self.guides = guides
    end
    local thickness = engine.Pixel:Px(1, guides)
    if x then
        guides.vertical:ClearAllPoints()
        guides.vertical:SetPoint("TOP", UIParent, "TOP", x, 0)
        guides.vertical:SetPoint("BOTTOM", UIParent, "BOTTOM", x, 0)
        guides.vertical:SetWidth(thickness)
    end
    if y then
        guides.horizontal:ClearAllPoints()
        guides.horizontal:SetPoint("LEFT", UIParent, "LEFT", 0, y)
        guides.horizontal:SetPoint("RIGHT", UIParent, "RIGHT", 0, y)
        guides.horizontal:SetHeight(thickness)
    end
    guides.vertical:SetShown(x ~= nil)
    guides.horizontal:SetShown(y ~= nil)
    guides:SetShown(x ~= nil or y ~= nil)
    local token = {}
    guides.token = token
    if not hold then
        C_Timer.After(1.5, function() if guides.token == token then guides:Hide() end end)
    end
end

function Layout:HideGuides()
    if guides then
        guides.token = nil
        guides:Hide()
    end
end

-- Painting and the toolbar --------------------------------------------------------------

local function editTarget()
    local id = hovered or selected
    local entry = id and entries[id]
    if entry and movers[id] and movers[id]:IsShown() then return entry end
end

-- Plain: accent edge. Hovered: lighter fill. Selected: lighter fill, white
-- edge. Partly covering another frame: orange edge. The size shows while
-- hovered, selected or dragged.
local function paint(entry)
    local mover = movers[entry.id]
    if not mover then return end
    local isSelected, isHovered = selected == entry.id, hovered == entry.id
    local border = overlapping[entry.id] and "warning" or isSelected and "text" or "accent"
    local active = isSelected or isHovered or mover.dragging
    engine.Skin:Flat(mover, active and "hover" or "control", border)
    if active then
        local width, height = entry.spec.size()
        mover.size:SetText(string.format("%d x %d", math.floor(engine.SafeNumber(width, 0) + 0.5),
            math.floor(engine.SafeNumber(height, 0) + 0.5)))
    end
    mover.size:SetShown(active and true or false)
end

local function paintAll()
    for _, entry in ipairs(order) do paint(entry) end
end

local function setBox(box, value)
    if box:HasFocus() then return end
    box:SetText(value and tostring(math.floor(value + 0.5)) or "")
    box:UpdatePlaceholder()
end

local function updateToolbar()
    if not toolbar or not unlocked then return end
    local saved = settings() or {}
    toolbar.grid:SetText(saved.grid and "Grid: on" or "Grid: off")
    toolbar.snap:SetText(saved.snap and "Snap: on" or "Snap: off")
    toolbar.align:SetText(saved.align ~= false and "Align: on" or "Align: off")
    toolbar.align:SetEnabled(not saved.snap)
    toolbar.undo:SetEnabled(#history > 0)
    toolbar.revert:SetEnabled(next(sessionStart) ~= nil)
    local entry = editTarget()
    local position = entry and entry.spec.get()
    if entry then
        local text = label(entry) .. string.format("  x %d  y %d", math.floor(position.x + 0.5),
            math.floor(position.y + 0.5))
        if lastAligned and lastAligned.id == entry.id then text = text .. "  -  aligned with " .. lastAligned.label end
        if overlapping[entry.id] then text = text .. "  -  overlaps " .. overlapping[entry.id] end
        toolbar.info:SetText(text)
    else
        toolbar.info:SetText("Click a frame to select it; arrow keys nudge it, Ctrl+Z undoes.")
    end
    setBox(toolbar.x, position and position.x)
    setBox(toolbar.y, position and position.y)
    toolbar.x:EnableMouse(entry ~= nil)
    toolbar.y:EnableMouse(entry ~= nil)
end

local function refreshEditor()
    refreshOverlaps()
    paintAll()
    updateToolbar()
end

-- Moving and history ---------------------------------------------------------------------

local function same(a, b)
    return a and b and math.abs(a.x - b.x) < 0.01 and math.abs(a.y - b.y) < 0.01
end

-- Every move goes through here: x, y is the new centre. Save it in the
-- entry's own anchor, apply through the module, re-place the mover, and
-- (record) remember where it was for undo.
local function commit(entry, x, y, record)
    local position = entry.spec.get()
    local before = centre(entry)
    local width, height = sizeOf(entry)
    position.x, position.y = Layout:OffsetsFor(position, x, y, width, height)
    local mover = movers[entry.id]
    if mover then Layout:Place(mover, position) end
    if same(before, centre(entry)) then
        refreshEditor()
        return true
    end
    applyEntry(entry)
    if record then
        sessionStart[entry.id] = sessionStart[entry.id] or before
        history[#history + 1] = { entry = entry, before = before }
        if #history > HISTORY_LIMIT then table.remove(history, 1) end
    end
    refreshEditor()
    return true
end

local function clearHistory()
    history, sessionStart, lastAligned = {}, {}, nil
end

function Layout:CanUndo() return #history > 0 end
function Layout:HasSessionMoves() return next(sessionStart) ~= nil end

function Layout:Undo()
    while #history > 0 do
        local step = table.remove(history)
        local entry = step.entry
        if entries[entry.id] == entry then
            commit(entry, step.before.x, step.before.y, false)
            local pending = false
            for _, other in ipairs(history) do
                if other.entry == entry then pending = true; break end
            end
            if not pending then sessionStart[entry.id] = nil end
            lastAligned = nil
            refreshEditor()
            return true
        end
    end
    refreshEditor()
    return false
end

-- One frame back to where it stood when the editor opened.
function Layout:RevertEntry(entry)
    local start = entry and sessionStart[entry.id]
    if not start then return false end
    commit(entry, start.x, start.y, false)
    sessionStart[entry.id] = nil
    for i = #history, 1, -1 do
        if history[i].entry == entry then table.remove(history, i) end
    end
    refreshEditor()
    return true
end

function Layout:Revert()
    local count = 0
    for _, entry in ipairs(order) do
        if self:RevertEntry(entry) then count = count + 1 end
    end
    return count
end

function Layout:Nudge(entry, dx, dy)
    if not unlocked or not entry then return false end
    local saved = settings() or {}
    local step = saved.snap and gridSize() or (key(IsShiftKeyDown) and 10 or 1)
    local position = centre(entry)
    lastAligned = nil
    return commit(entry, position.x + dx * step, position.y + dy * step, true)
end

-- A typed offset for the edited frame ("x" or "y"), in its own anchor's
-- terms: a whole number that keeps the frame's centre on the screen.
function Layout:SetOffset(entry, axis, value)
    value = tonumber(value)
    if not unlocked or not entry or (axis ~= "x" and axis ~= "y") then return nil, "Select a frame first." end
    local saved = entry.spec.get()
    local copy = { point = saved.point, relPoint = saved.relPoint, stack = saved.stack, x = saved.x, y = saved.y }
    copy[axis] = 0
    local width, height = sizeOf(entry)
    local baseX, baseY = self:CentreOf(copy, width, height)
    local base = axis == "x" and baseX or baseY
    local limit = (axis == "x" and UIParent:GetWidth() or UIParent:GetHeight()) / 2
    local low, high = math.ceil(-limit - base), math.floor(limit - base)
    if not value or value ~= value or value < low or value > high then
        return nil, string.format("Enter a number from %d to %d.", low, high)
    end
    copy[axis] = math.floor(value + 0.5)
    local x, y = self:CentreOf(copy, width, height)
    lastAligned = nil
    return commit(entry, x, y, true)
end

function Layout:Select(entry)
    local id = entry and entry.id
    local previous = selected and movers[selected]
    selected = id
    if previous and previous.EnableKeyboard then previous:EnableKeyboard(false) end
    local mover = id and movers[id]
    if mover and mover.EnableKeyboard and not InCombatLockdown() then mover:EnableKeyboard(true) end
    refreshEditor()
end

function Layout:GetSelected()
    return selected and entries[selected]
end

-- Movers -----------------------------------------------------------------------------------

local function droppedPosition(mover)
    local x, y = mover:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    if not x or not y or not parentX or not parentY then return nil end
    local ratio = mover:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return { x = x * ratio - parentX, y = y * ratio - parentY }
end

local function stopDrag(mover, save)
    if not mover.dragging then return end
    mover.dragging = false
    mover:SetScript("OnUpdate", nil)
    mover:StopMovingOrSizing()
    Layout:HideGuides()
    local entry = mover.entry
    if not save then
        Layout:Place(mover, entry.spec.get())
        paint(entry)
        return
    end
    local dropped = droppedPosition(mover)
    if not dropped then
        Layout:Place(mover, entry.spec.get())
        error("AuroEngine: could not determine where " .. entry.spec.label .. " was dropped; it was not moved.")
    end
    local saved = settings()
    local x, y
    if saved and saved.snap then
        local size = gridSize()
        x, y = math.floor(dropped.x / size + 0.5) * size, math.floor(dropped.y / size + 0.5) * size
    else
        x, y = math.floor(dropped.x + 0.5), math.floor(dropped.y + 0.5)
    end
    lastAligned = nil
    local bestX, bestY = Layout:FindAlignment(entry, { x = x, y = y })
    if bestX or bestY then
        x, y = x + (bestX and bestX.delta or 0), y + (bestY and bestY.delta or 0)
        Layout:ShowGuides(bestX and bestX.at, bestY and bestY.at)
        local name = bestX and bestY and bestX.label ~= bestY.label and (bestX.label .. " and " .. bestY.label)
            or (bestX or bestY).label
        lastAligned = { id = entry.id, label = name }
    end
    commit(entry, x, y, true)
end

-- While dragging, the guides show what the frame would meet.
local function preview(mover, elapsed)
    mover.previewElapsed = (mover.previewElapsed or 0) + (elapsed or 0)
    if mover.previewElapsed < 0.05 then return end
    mover.previewElapsed = 0
    local dropped = droppedPosition(mover)
    local bestX, bestY
    if dropped then bestX, bestY = Layout:FindAlignment(mover.entry, dropped) end
    if bestX or bestY then Layout:ShowGuides(bestX and bestX.at, bestY and bestY.at, true) else Layout:HideGuides() end
end

local function createMover(entry)
    local mover = CreateFrame("Button", nil, UIParent)
    mover.entry, mover.key = entry, entry.key
    mover:SetFrameStrata("DIALOG")
    mover:SetMovable(true)
    mover:SetClampedToScreen(true)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    mover:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    engine.Skin:Flat(mover, "control", "accent")
    mover.label = engine.UI.Text(mover, "", "body", "text")
    mover.label:SetPoint("CENTER")
    mover.size = engine.UI.Text(mover, "", "small", "muted")
    mover.size:SetPoint("BOTTOM", mover, "BOTTOM", 0, 2)
    mover.size:Hide()
    mover:SetScript("OnEnter", function(self)
        hovered = self.entry.id
        paint(self.entry)
        updateToolbar()
    end)
    mover:SetScript("OnLeave", function(self)
        if hovered == self.entry.id then hovered = nil end
        paint(self.entry)
        updateToolbar()
    end)
    mover:SetScript("OnDragStart", function(self)
        if InCombatLockdown() or not unlocked then return end
        Layout:Select(self.entry)
        self.dragging = true
        self.previewElapsed = 1
        self:SetScript("OnUpdate", preview)
        self:StartMoving()
        paint(self.entry)
    end)
    mover:SetScript("OnDragStop", function(self) stopDrag(self, true) end)
    -- Left-click selects; right-click returns the frame to where it stood when the editor opened.
    mover:SetScript("OnClick", function(self, button)
        if self.dragging then return end
        if button == "RightButton" then Layout:RevertEntry(self.entry) else Layout:Select(self.entry) end
    end)
    mover:SetScript("OnKeyDown", function(self, pressed)
        local delta = NUDGE_KEYS[pressed]
        local undo = pressed == "Z" and key(IsControlKeyDown)
        -- Everything else (Escape, movement, chat) reaches the game.
        if self.SetPropagateKeyboardInput and not InCombatLockdown() then
            self:SetPropagateKeyboardInput(not (delta or undo))
        end
        if undo then
            Layout:Undo()
        elseif delta then
            Layout:Nudge(editTarget() or self.entry, delta[1], delta[2])
        end
    end)
    mover:SetScript("OnHide", function(self)
        if hovered == self.entry.id then hovered = nil end
        if self.EnableKeyboard then self:EnableKeyboard(false) end
    end)
    return mover
end

-- The alignment grid ---------------------------------------------------------------------

local function line(parent, accent)
    local texture = parent:CreateTexture(nil, "BACKGROUND")
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
    engine.Skin:Texture(texture, accent and "accent" or "line", accent and 0.6 or 0.35)
    return texture
end

local function refreshGrid()
    local saved = settings()
    local show = unlocked and saved and saved.grid
    if not show then
        if grid then grid:Hide() end
        return
    end
    if not grid then
        grid = CreateFrame("Frame", nil, UIParent)
        grid:SetAllPoints(UIParent)
        grid:SetFrameStrata("BACKGROUND")
        grid.lines = {}
    end
    local size = gridSize()
    if grid.size ~= size then
        for _, texture in ipairs(grid.lines) do texture:Hide() end
        grid.lines = {}
        local width, height = UIParent:GetWidth(), UIParent:GetHeight()
        local columns, rows = math.ceil(width / 2 / size), math.ceil(height / 2 / size)
        for i = -columns, columns do
            local texture = line(grid, i == 0)
            texture:SetSize(engine.Pixel:Px(1, grid), height)
            texture:SetPoint("CENTER", grid, "CENTER", i * size, 0)
            grid.lines[#grid.lines + 1] = texture
        end
        for i = -rows, rows do
            local texture = line(grid, i == 0)
            texture:SetSize(width, engine.Pixel:Px(1, grid))
            texture:SetPoint("CENTER", grid, "CENTER", 0, i * size)
            grid.lines[#grid.lines + 1] = texture
        end
        grid.size = size
    end
    grid.opacity = gridOpacity()
    grid:SetAlpha(grid.opacity)
    grid:Show()
end

-- The toolbar -------------------------------------------------------------------------

local function toolbarButton(parent, text, x, action)
    local control = engine.UI.Button(parent, text, 72, 22, action)
    control:SetPoint("TOPRIGHT", parent, "TOPRIGHT", x, -8)
    return control
end

local function offsetBox(parent, axis, x)
    local box = engine.UI.EditBox(parent, 64, 22, axis:upper())
    box:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", x, 8)
    box:SetMaxLetters(6)
    box:SetScript("OnEnterPressed", function(self)
        local ok, failure = Layout:SetOffset(editTarget(), axis, self:GetText())
        if not ok and failure then print("AuroUI: " .. failure) end
        self:ClearFocus()
        updateToolbar()
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        updateToolbar()
    end)
    return box
end

local function createToolbar()
    local frame = CreateFrame("Frame", "AuroEngineLayoutToolbar", UIParent)
    frame:SetSize(700, 66)
    frame:SetPoint("TOP", UIParent, "TOP", 0, -80)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    engine.Skin:Flat(frame, "opaque", "accent")
    engine.Skin:Shadow(frame)
    frame.title = engine.UI.Text(frame, "", "label", "accent")
    frame.title:SetPoint("TOPLEFT", 12, -12)
    frame.lock = toolbarButton(frame, "Lock", -8, function() Layout:SetUnlocked(false) end)
    frame.revert = toolbarButton(frame, "Revert", -84, function() Layout:Revert() end)
    frame.undo = toolbarButton(frame, "Undo", -160, function() Layout:Undo() end)
    frame.align = toolbarButton(frame, "Align", -236, function() Layout:SetOption("align") end)
    frame.snap = toolbarButton(frame, "Snap", -312, function() Layout:SetOption("snap") end)
    frame.grid = toolbarButton(frame, "Grid", -388, function() Layout:SetOption("grid") end)
    frame.y = offsetBox(frame, "y", -8)
    frame.x = offsetBox(frame, "x", -78)
    frame.info = engine.UI.Text(frame, "", "body", "muted")
    frame.info:SetPoint("BOTTOMLEFT", 12, 12)
    frame.info:SetPoint("RIGHT", frame.x, "LEFT", -10, 0)
    frame.info:SetWordWrap(false)
    frame:Hide()
    -- Escape hides the toolbar through UISpecialFrames; that finishes editing.
    -- Set after the initial Hide so creating the toolbar does not lock.
    frame:SetScript("OnHide", function()
        if unlocked then Layout:SetUnlocked(false) end
    end)
    UISpecialFrames[#UISpecialFrames + 1] = "AuroEngineLayoutToolbar"
    return frame
end

local function refreshToolbar(count)
    if not unlocked then
        if toolbar and toolbar:IsShown() then toolbar:Hide() end
        return
    end
    toolbar = toolbar or createToolbar()
    toolbar.title:SetText(count > 0 and "AuroUI layout - drag to move" or "AuroUI layout - nothing to move")
    toolbar:Show()
    updateToolbar()
end

function Layout:Refresh()
    local count = 0
    for _, entry in ipairs(order) do
        local mover = movers[entry.id]
        if unlocked and isActive(entry) then
            mover = mover or createMover(entry)
            movers[entry.id] = mover
            local width, height = entry.spec.size()
            mover:SetSize(width, height)
            -- The label stays inside its box: wrapped to the box's width, and
            -- on narrow boxes (side bars, the raid tab) just the frame's name,
            -- small and on one line, so neighbours' labels never run into each
            -- other or off screen.
            local narrow = width < 140
            engine.Media:SetFont(mover.label, narrow and "small" or "body")
            mover.label:SetWidth(math.max(width - 4, 1))
            mover.label:SetWordWrap(not narrow)
            mover.label:SetJustifyH("CENTER")
            mover.label:SetText(narrow and entry.spec.label or label(entry))
            if not mover.dragging then self:Place(mover, entry.spec.get()) end
            mover:Show()
            count = count + 1
        elseif mover then
            stopDrag(mover, false)
            mover:Hide()
        end
    end
    if selected and not (movers[selected] and movers[selected]:IsShown()) then selected = nil end
    refreshGrid()
    refreshOverlaps()
    paintAll()
    refreshToolbar(count)
    engine:RefreshOptions()
end

function Layout:SetUnlocked(value)
    value = not not value
    if value and InCombatLockdown() then
        engine:Verify("AuroEngine", "layout.combatRefused", true)
        return nil, "Frames cannot be moved during combat."
    end
    if value and engine.EditMode and engine.EditMode:IsActive() then
        return nil, "Close Blizzard's Edit Mode first."
    end
    if value and not settings() then return nil, "Settings are not initialized." end
    if unlocked == value then return true end
    unlocked = value
    clearHistory()
    if not value then
        self:Select(nil)
        self:HideGuides()
    end
    -- Re-measure the grid each time editing starts, in case the screen size changed.
    if value and grid then grid.size = nil end
    self:Refresh()
    engine:Fire("LayoutUnlocked", value)
    return true
end

-- Toggles a boolean layout option ("grid", "snap" or "align") or sets the grid
-- size or opacity.
function Layout:SetOption(name, value)
    local saved = settings()
    if not saved then return nil, "Settings are not initialized." end
    if name == "grid" or name == "snap" then
        if value == nil then value = not saved[name] end
        saved[name] = not not value
    elseif name == "align" then
        if value == nil then value = saved.align == false end
        saved.align = not not value
    elseif name == "gridSize" then
        if type(value) ~= "number" or value < 8 or value > 64 or value % 1 ~= 0 then
            return nil, "Grid spacing must be a whole number from 8 to 64."
        end
        saved.gridSize = value
    elseif name == "gridOpacity" then
        if type(value) ~= "number" or value < 0.2 or value > 1 then
            return nil, "Grid opacity must be from 20% to 100%."
        end
        saved.gridOpacity = value
    else
        return nil, "Unknown layout option."
    end
    self:Refresh()
    return true
end

-- Restores default positions for one owner, or every owner when nil.
-- Returns the number of frames reset. Resets are not undone (they are confirmed).
function Layout:Reset(owner)
    if InCombatLockdown() then return nil, "Positions cannot be reset during combat." end
    local count = 0
    for _, entry in ipairs(order) do
        -- Frames the player placed (Boxes) stay unless their owner is reset by name.
        if (owner == nil and not entry.spec.userPlaced) or entry.owner == owner then
            local mover = movers[entry.id]
            if mover then stopDrag(mover, false) end
            local position, default = entry.spec.get(), self:GetDefault(entry)
            position.x, position.y = default.x, default.y
            position.point, position.relPoint, position.stack = default.point, default.relPoint, default.stack
            applyEntry(entry)
            count = count + 1
        end
    end
    if owner and count == 0 then return nil, "No movable frames are registered for " .. owner .. "." end
    clearHistory()
    self:Refresh()
    return count
end

-- Puts every AuroUI frame in the profile where the named layout places it.
-- Modules hear LayoutPresetChanged first, so sizes and arrangement the layout
-- sets are in place before the frames move. Moves made since are replaced.
function Layout:ApplyLayout(name)
    if not layoutNames[name] then return nil, "There is no layout named " .. tostring(name) .. "." end
    if InCombatLockdown() then return nil, "Layouts cannot change during combat." end
    local saved = settings()
    if not saved then return nil, "AuroUI settings are not available." end
    saved.preset = name
    engine:Fire("LayoutPresetChanged", name)
    local ok, failure = self:Reset()
    if not ok then return nil, failure end
    return true
end

-- A layout the player chose: applied now, or once combat ends (the latest
-- choice wins). Returns whether it worked and a line to show the player.
function Layout:ChooseLayout(name)
    if not layoutNames[name] then return nil, "There is no layout named " .. tostring(name) .. "." end
    if InCombatLockdown() then
        engine:WhenSafe("Layout:choose", function()
            local ok, failure = Layout:ApplyLayout(name)
            print("AuroUI: " .. (ok and (layoutNames[name] .. " is now the layout.") or failure))
        end)
        return true, layoutNames[name] .. " will be the layout when combat ends."
    end
    local ok, failure = self:ApplyLayout(name)
    if not ok then return nil, failure end
    return true, layoutNames[name] .. " is now the layout."
end

function engine:BuildLayoutSettings()
    local saved = settings() or {}
    local function useLayout(name)
        local ok, message = Layout:ChooseLayout(name)
        if engine.SetOptionsStatus then engine:SetOptionsStatus(message) end
        if not ok then print("AuroUI: " .. message) end
    end
    local result = {
        { type = "header", label = "Layouts" },
        { type = "note", label = "Active layout", text = function()
            return "This profile uses " .. Layout:GetLayoutLabel() .. ". Choosing a layout moves every AuroUI "
                .. "frame to its place; frames you moved yourself move too."
        end },
    }
    local blurbs = {
        aurochs = "AuroUI's own layout: unit frames above the action bars.",
        classic = "Blizzard's Classic places and sizes: unit frames at the top left, in AuroUI's look.",
        modern = "Blizzard's Modern places and sizes: unit frames around the centre, in AuroUI's look.",
    }
    for _, layout in ipairs(Layout.LAYOUTS) do
        result[#result + 1] = {
            type = "button", label = "Use " .. layout.label, confirm = true,
            description = blurbs[layout.value],
            disabled = function() return Layout:GetActiveLayout() == layout.value end,
            disabledReason = "This profile already uses " .. layout.label .. ".",
            action = function() useLayout(layout.value) end,
        }
    end
    for _, setting in ipairs({
        { type = "header", label = "Move mode" },
        { type = "toggle", label = "Unlock frames",
          description = "Show a labeled mover for every frame AuroUI can move. Click one to select it; arrow keys "
              .. "nudge it (Shift for 10), Ctrl+Z undoes, right-click returns it. Escape or Lock finishes. "
              .. "Combat closes the editor without saving an unfinished drag.",
          get = function() return Layout:IsUnlocked() end,
          set = function(value)
              local ok, failure = Layout:SetUnlocked(value)
              if not ok then print("AuroUI: " .. failure) end
          end },
        { type = "header", label = "Alignment" },
        { type = "toggle", label = "Show alignment grid",
          description = "Draw a screen-centred grid while frames are unlocked. Centre lines use the accent.",
          get = function() return saved.grid end,
          set = function(value) assert(Layout:SetOption("grid", value)) end },
        { type = "range", label = "Grid spacing", min = 8, max = 64, step = 4,
          description = "Distance between grid lines, used for snapping too.",
          get = function() return gridSize() end,
          set = function(value) assert(Layout:SetOption("gridSize", value)) end },
        { type = "range", label = "Grid opacity", min = 0.2, max = 1, step = 0.05,
          format = function(value) return math.floor(value * 100 + 0.5) .. "%" end,
          description = "How strongly the grid is drawn. Lower it to see the frames under the grid.",
          get = function() return gridOpacity() end,
          set = function(value) assert(Layout:SetOption("gridOpacity", value)) end },
        { type = "toggle", label = "Snap dropped frames to grid",
          description = "A dropped frame's centre lands on the nearest grid point.",
          get = function() return saved.snap end,
          set = function(value) assert(Layout:SetOption("snap", value)) end },
        { type = "toggle", label = "Align with nearby frames",
          description = "A dropped frame's edges meet other frames' and the screen's edges, and centres meet "
              .. "centres, when within 8 units. Guide lines show where. Off while snapping to the grid.",
          get = function() return saved.align ~= false end,
          set = function(value) assert(Layout:SetOption("align", value)) end },
        { type = "header", label = "Reset positions" },
        { type = "button", label = "Reset all positions", confirm = true,
          description = "Return every module's frames to their places in the active layout. Boxes stay; "
              .. "Reset Boxes below moves them.",
          action = function()
              local ok, failure = Layout:Reset()
              if not ok then print("AuroUI: " .. failure) end
          end },
    }) do
        result[#result + 1] = setting
    end
    -- The Boxes section goes before Reset positions.
    if engine.Boxes and engine.Boxes.entries then
        local at = #result + 1
        for i, setting in ipairs(result) do
            if setting.type == "header" and setting.label == "Reset positions" then at = i; break end
        end
        for offset, setting in ipairs(engine.Boxes:BuildSettings()) do
            table.insert(result, at + offset - 1, setting)
        end
    end
    for _, owner in ipairs(Layout:GetOwners()) do
        result[#result + 1] = {
            type = "button", label = "Reset " .. owner, confirm = true,
            description = "Return only " .. owner .. "'s frames to their places in the active layout.",
            action = function()
                local ok, failure = Layout:Reset(owner)
                if not ok then print("AuroUI: " .. failure) end
            end,
        }
    end
    return result
end

events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", function()
    if not unlocked then return end
    for _, mover in pairs(movers) do stopDrag(mover, false) end
    unlocked = false
    clearHistory()
    selected, hovered = nil, nil
    Layout:HideGuides()
    Layout:Refresh()
    engine:Fire("LayoutUnlocked", false)
    engine:Verify("AuroEngine", "layout.combatClosed", true)
    print("AuroUI: layout editing closed for combat; unfinished moves were not saved.")
end)

-- Frames measured from the action stack follow it when it grows or shrinks.
local function followStack()
    local moved = false
    for _, entry in ipairs(order) do
        local position = entry.spec.get()
        if type(position) == "table" and position.stack and isActive(entry) then
            applyEntry(entry)
            moved = true
        end
    end
    if moved and unlocked then Layout:Refresh() end
end
engine:On("BottomStackChanged", followStack)
-- Frames anchored to an edge move with its inset.
engine:On("InsetsChanged", function(edge)
    local moved = false
    for _, entry in ipairs(order) do
        local position = entry.spec.get()
        local relative = type(position) == "table" and (position.relPoint or position.point)
        if relative and not position.stack and isActive(entry) then
            local side = vertical(relative)
            if (edge == "TOP" and side > 0) or (edge == "BOTTOM" and side < 0) then
                applyEntry(entry)
                moved = true
            end
        end
    end
    if edge == "BOTTOM" and not (Layout.GetBottomStack and Layout:GetBottomStack()) then followStack() end
    if moved and unlocked then Layout:Refresh() end
end)

-- Another profile's positions are other tables: history cannot apply to them.
engine:On("ProfileChanged", function()
    clearHistory()
    if unlocked then Layout:Refresh() end
end)

engine.Skin:OnChange(function()
    if grid then grid.size = nil end
    refreshGrid()
    if guides then
        engine.Skin:Texture(guides.vertical, "accent", 0.9)
        engine.Skin:Texture(guides.horizontal, "accent", 0.9)
    end
    paintAll()
end)

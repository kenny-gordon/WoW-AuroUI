-- Shared layout editor. Modules register their movable frames here; the
-- engine owns movers, the alignment grid and resets, while each module keeps
-- its positions in its own profile settings and repositions its own frames.
local _, engine = ...
local Layout = {}
engine.Layout = Layout

local entries, order = {}, {}
local movers = {}
local unlocked = false
local toolbar, grid
local events = CreateFrame("Frame")

local function settings()
    return engine.settings and engine.settings.layout
end

local function gridSize()
    local saved = settings()
    local size = saved and saved.gridSize
    if type(size) == "number" and size >= 8 and size <= 64 then return size end
    return 32
end

local function isActive(entry)
    return entry.spec.isActive == nil or entry.spec.isActive()
end

local function applyEntry(entry)
    engine:Fire("LayoutChanged", entry.owner, entry.key)
    return engine:WhenSafe("Layout:" .. entry.id, entry.spec.apply)
end

function Layout:Place(frame, position)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", position.x, position.y)
end

local function validPosition(position)
    return type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
end

-- spec: label, get() -> saved {x, y} table (centre offsets from UIParent's
-- centre), default {x, y}, size() -> width, height, apply() to reposition the
-- module's frame, optional isActive() -> whether a mover is shown.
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
    assert(validPosition(spec.default), "AuroEngine: layout entries require a default position.")
    local entry = { owner = owner, key = key, id = id, spec = spec }
    entries[id] = entry
    order[#order + 1] = entry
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

local function stopDrag(mover, save)
    if not mover.dragging then return end
    mover.dragging = false
    mover:StopMovingOrSizing()
    local entry = mover.entry
    local position = entry.spec.get()
    if save then
        local x, y = mover:GetCenter()
        local parentX, parentY = UIParent:GetCenter()
        if not x or not y or not parentX or not parentY then
            Layout:Place(mover, position)
            error("AuroEngine: could not determine where " .. entry.spec.label .. " was dropped; it was not moved.")
        end
        local ratio = mover:GetEffectiveScale() / UIParent:GetEffectiveScale()
        x, y = x * ratio - parentX, y * ratio - parentY
        local saved = settings()
        if saved and saved.snap then
            local size = gridSize()
            x, y = math.floor(x / size + 0.5) * size, math.floor(y / size + 0.5) * size
        else
            x, y = math.floor(x + 0.5), math.floor(y + 0.5)
        end
        position.x, position.y = x, y
    end
    Layout:Place(mover, position)
    if save then applyEntry(entry) end
end

local function createMover(entry)
    local mover = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
    mover.entry, mover.key = entry, entry.key
    mover:SetFrameStrata("DIALOG")
    mover:SetMovable(true)
    mover:SetClampedToScreen(true)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    engine.Skin:Flat(mover, "control", "accent")
    mover.label = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mover.label:SetPoint("CENTER")
    engine.Skin:Text(mover.label, "text")
    mover:SetScript("OnEnter", function(self) engine.Skin:Flat(self, "hover", "accent") end)
    mover:SetScript("OnLeave", function(self) engine.Skin:Flat(self, "control", "accent") end)
    mover:SetScript("OnDragStart", function(self)
        if InCombatLockdown() or not unlocked then return end
        self.dragging = true
        self:StartMoving()
    end)
    mover:SetScript("OnDragStop", function(self) stopDrag(self, true) end)
    return mover
end

local function line(parent, accent)
    local texture = parent:CreateTexture(nil, "BACKGROUND")
    local color = accent and engine.Skin.colors.accent or engine.Skin.colors.line
    texture:SetColorTexture(color[1], color[2], color[3], accent and 0.6 or 0.35)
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
            texture:SetSize(1, height)
            texture:SetPoint("CENTER", grid, "CENTER", i * size, 0)
            grid.lines[#grid.lines + 1] = texture
        end
        for i = -rows, rows do
            local texture = line(grid, i == 0)
            texture:SetSize(width, 1)
            texture:SetPoint("CENTER", grid, "CENTER", 0, i * size)
            grid.lines[#grid.lines + 1] = texture
        end
        grid.size = size
    end
    grid:Show()
end

local function toolbarButton(parent, text, x, action)
    local control = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    control:SetSize(72, 20)
    control:SetPoint("RIGHT", parent, "RIGHT", x, 0)
    control:SetText(text)
    control:SetScript("OnClick", action)
    return control
end

local function createToolbar()
    local frame = CreateFrame("Frame", "AuroEngineLayoutToolbar", UIParent, "BackdropTemplate")
    frame:SetSize(420, 32)
    frame:SetPoint("TOP", UIParent, "TOP", 0, -80)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    engine.Skin:Flat(frame, "opaque", "accent")
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("LEFT", 12, 0)
    engine.Skin:Text(frame.title, "accent")
    frame.lock = toolbarButton(frame, "Lock", -8, function() Layout:SetUnlocked(false) end)
    frame.snap = toolbarButton(frame, "Snap", -84, function() Layout:SetOption("snap") end)
    frame.grid = toolbarButton(frame, "Grid", -160, function() Layout:SetOption("grid") end)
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
    local saved = settings() or {}
    toolbar.title:SetText(count > 0 and "AuroUI layout - drag to move" or "AuroUI layout - nothing to move")
    toolbar.grid:SetText(saved.grid and "Grid: on" or "Grid: off")
    toolbar.snap:SetText(saved.snap and "Snap: on" or "Snap: off")
    toolbar:Show()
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
            mover.label:SetText(entry.owner .. ": " .. entry.spec.label)
            if not mover.dragging then self:Place(mover, entry.spec.get()) end
            mover:Show()
            count = count + 1
        elseif mover then
            stopDrag(mover, false)
            mover:Hide()
        end
    end
    refreshGrid()
    refreshToolbar(count)
    engine:RefreshOptions()
end

function Layout:SetUnlocked(value)
    value = not not value
    if value and InCombatLockdown() then return nil, "Frames cannot be moved during combat." end
    if value and not settings() then return nil, "Settings are not initialized." end
    if unlocked == value then return true end
    unlocked = value
    -- Re-measure the grid each time editing starts, in case the screen size changed.
    if value and grid then grid.size = nil end
    self:Refresh()
    return true
end

-- Toggles a boolean layout option ("grid" or "snap") or sets the grid size.
function Layout:SetOption(key, value)
    local saved = settings()
    if not saved then return nil, "Settings are not initialized." end
    if key == "grid" or key == "snap" then
        if value == nil then value = not saved[key] end
        saved[key] = not not value
    elseif key == "gridSize" then
        if type(value) ~= "number" or value < 8 or value > 64 or value % 1 ~= 0 then
            return nil, "Grid spacing must be a whole number from 8 to 64."
        end
        saved.gridSize = value
    else
        return nil, "Unknown layout option."
    end
    self:Refresh()
    return true
end

-- Restores default positions for one owner, or every owner when nil.
-- Returns the number of frames reset.
function Layout:Reset(owner)
    if InCombatLockdown() then return nil, "Positions cannot be reset during combat." end
    local count = 0
    for _, entry in ipairs(order) do
        if owner == nil or entry.owner == owner then
            local mover = movers[entry.id]
            if mover then stopDrag(mover, false) end
            local position = entry.spec.get()
            position.x, position.y = entry.spec.default.x, entry.spec.default.y
            applyEntry(entry)
            count = count + 1
        end
    end
    if owner and count == 0 then return nil, "No movable frames are registered for " .. owner .. "." end
    self:Refresh()
    return count
end

function engine:BuildLayoutSettings()
    local saved = settings() or {}
    local result = {
        { type = "header", label = "Move mode" },
        { type = "toggle", label = "Unlock frames",
          description = "Show a labeled mover for every frame AuroUI can move. Escape or Lock finishes. "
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
        { type = "toggle", label = "Snap dropped frames to grid",
          description = "A dropped frame's centre lands on the nearest grid point.",
          get = function() return saved.snap end,
          set = function(value) assert(Layout:SetOption("snap", value)) end },
        { type = "header", label = "Reset positions" },
        { type = "button", label = "Reset all positions", confirm = true,
          description = "Return every module's frames to their default positions.",
          action = function()
              local ok, failure = Layout:Reset()
              if not ok then print("AuroUI: " .. failure) end
          end },
    }
    for _, owner in ipairs(Layout:GetOwners()) do
        result[#result + 1] = {
            type = "button", label = "Reset " .. owner, confirm = true,
            description = "Return only " .. owner .. "'s frames to their default positions.",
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
    Layout:Refresh()
    print("AuroUI: layout editing closed for combat; unfinished moves were not saved.")
end)

engine.Skin:OnChange(function()
    if grid then grid.size = nil end
    refreshGrid()
end)

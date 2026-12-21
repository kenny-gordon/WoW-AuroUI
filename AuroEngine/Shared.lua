-- Values modules share so they line up without reading each other's frames.
--
-- Shared values (ENG-09): Layout:Publish(owner, name, value) and
-- Layout:GetShared(name). A name belongs to the module that published it
-- until that module clears it (value nil) or turns off; nil to a reader means
-- "nobody provides this", so readers always need a fallback. Fires
-- LayoutShared(name, value). Values coordinate features; no module positions
-- itself from another module's geometry. Names in use:
--   panelClock    true      AuroPanel shows the time (AuroMaps hides its clock)
--   panelAddons   true      AuroPanel shows the addon menu (AuroMaps may hide its button)
--   panelEdge     "TOP"|"BOTTOM"  the screen edge AuroPanel sits on
--   panelProgress true      AuroPanel shows progress bars (AuroBars' step aside in Aurochs)
--   panelMenus    true      AuroPanel hosts the micro menu and bags (AuroBars' step aside in Aurochs)
--   minimapLeft   number    AuroMaps: the map's left edge, UIParent units from the left
--   minimapAddons "panel"   AuroMaps wants Blizzard's addon menu in AuroPanel
--   bagToggle     function  AuroBags: toggles its bag window (AuroPanel's Bags readout)
--
-- Bottom stack: the top of the bottom-centre action rows, in UIParent units
-- from the screen bottom. Each owner reports its own; the highest wins. Fires
-- BottomStackChanged(top).
--
-- Insets (ENG-71): a strip along the top or bottom edge reserved by a module
-- (AuroPanel). The largest request per edge wins. Placed Blizzard frames
-- anchored to that edge move by it (see Native.lua), and so do module frames
-- whose saved position is anchored to it (see Layout.lua). Fires InsetsChanged.
local _, engine = ...
local Layout = engine.Layout

local shared, publishers = {}, {}
local stacks = {}
local insets = { TOP = {}, BOTTOM = {} }

local function checkOwner(owner)
    assert(type(owner) == "string" and owner ~= "", "AuroEngine: an owner is required.")
end

function Layout:Publish(owner, name, value)
    checkOwner(owner)
    assert(type(name) == "string" and name:match("^%a[%w_]*$"), "AuroEngine: shared value names must be identifiers.")
    local publisher = publishers[name]
    if publisher and publisher ~= owner then
        return nil, name .. " is already published by " .. publisher .. "."
    end
    publishers[name] = value ~= nil and owner or nil
    if shared[name] == value then return true end
    shared[name] = value
    engine:Fire("LayoutShared", name, value)
    return true
end

function Layout:GetShared(name)
    return shared[name]
end

function Layout:GetPublisher(name)
    return publishers[name]
end

local function highest(list)
    local top
    for _, value in pairs(list) do
        if not top or value > top then top = value end
    end
    return top
end

function Layout:SetBottomStack(owner, top)
    checkOwner(owner)
    top = engine.SafeNumber(top)
    if top and top <= 0 then top = nil end
    local old = stacks[owner]
    if old == top or (old and top and math.abs(old - top) < 0.01) then return end
    local before = highest(stacks)
    stacks[owner] = top
    local after = highest(stacks)
    if before ~= after then engine:Fire("BottomStackChanged", after) end
end

function Layout:GetBottomStack()
    return highest(stacks)
end

function Layout:SetInset(owner, edge, size)
    checkOwner(owner)
    assert(insets[edge], "AuroEngine: insets are TOP or BOTTOM.")
    size = engine.SafeNumber(size)
    if size and size <= 0 then size = nil end
    if insets[edge][owner] == size then return end
    local before = self:GetInset(edge)
    insets[edge][owner] = size
    if self:GetInset(edge) ~= before then engine:Fire("InsetsChanged", edge, self:GetInset(edge)) end
end

function Layout:GetInset(edge)
    return highest(insets[edge] or {}) or 0
end

-- Everything an owner published or reserved (a module turning off).
function Layout:ReleaseShared(owner)
    for name, publisher in pairs(publishers) do
        if publisher == owner then self:Publish(owner, name, nil) end
    end
    if stacks[owner] then self:SetBottomStack(owner, nil) end
    for edge, list in pairs(insets) do
        if list[owner] then self:SetInset(owner, edge, nil) end
    end
end

local Handle = engine.ModuleHandle
function Handle:Publish(name, value) return Layout:Publish(self.name, name, value) end
function Handle:SetBottomStack(top) return Layout:SetBottomStack(self.name, top) end
function Handle:SetInset(edge, size) return Layout:SetInset(self.name, edge, size) end

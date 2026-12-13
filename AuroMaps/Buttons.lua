-- AuroMaps buttons: addon minimap buttons gathered into one flat drawer.
-- LibDBIcon buttons are found by name and through the library's creation
-- callback; other addons' buttons only when the player opts in, by
-- conservative rules. A dedicated collector, when loaded, owns the buttons.
--
-- Nothing is written on the buttons: what AuroMaps changed (parent, points,
-- size, strata, level, alpha, LibDBIcon's art) is recorded in its own weak
-- table and given back live when the drawer lets go.
local _, maps = ...
local engine = AuroEngine
local Skin = engine.Skin
local Try = maps.Try

local LAUNCHER = "LibDBIcon10_AuroUI"

-- Collectors AuroMaps yields to (addon folder names).
maps.COLLECTORS = { "HidingBar", "MinimapButtonButton", "MBB", "MinimapButtonBag", "MinimapButtonHub",
    "GlassMinimapBar", "ForeverMinimap" }

function maps.ButtonCollector()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or rawget(_G, "IsAddOnLoaded")
    if type(loaded) ~= "function" then return nil end
    for _, name in ipairs(maps.COLLECTORS) do
        local ok, isLoaded = pcall(loaded, name)
        if ok and isLoaded then return name end
    end
end

local collected = setmetatable({}, { __mode = "k" }) -- button -> what it was
maps.collected = collected
local order = {}

local function nameOf(frame)
    local ok, name = Try(frame, "GetName")
    return ok and engine.SafeString(name, nil) or nil
end

local function isProtected(frame)
    local ok, protected = Try(frame, "IsProtected")
    return ok and protected == true
end

-- Which buttons belong in the drawer --------------------------------------------------------

local function isLibDBIcon(name) return name:find("^LibDBIcon10_") ~= nil end

-- Blizzard's own controls and map pins from gathering, quest and waypoint
-- addons are never collected.
local IGNORE = {
    GameTimeFrame = true, TimeManagerClockButton = true, QueueStatusButton = true,
    ExpansionLandingPageMinimapButton = true, AddonCompartmentFrame = true,
    GarrisonLandingPageMinimapButton = true, FeedbackUIButton = true, HelpOpenTicketButton = true,
}
local IGNORE_WORDS = { "pin", "node", "note", "questie", "handynotes", "gathermate", "gatherer", "tomtom",
    "routes", "waypoint", "arrow", "hbd", "blip", "auromaps" }

function maps.IsOtherAddonButton(child, name)
    if IGNORE[name] or name:find("^Mini[Mm]ap") or name:find("^AuroMaps") then return false end
    local ok, kind = Try(child, "GetObjectType")
    if not ok or kind ~= "Button" then return false end
    local lower = name:lower()
    for _, word in ipairs(IGNORE_WORDS) do
        if lower:find(word, 1, true) then return false end
    end
    if not (lower:find("minimap", 1, true) or lower:find("button", 1, true)) then return false end
    local w, h = maps.Number(child, "GetWidth", 0), maps.Number(child, "GetHeight", 0)
    return w >= 16 and w <= 40 and h >= 16 and h <= 40
end

function maps:IsCollectable(child)
    if type(child) ~= "table" or collected[child] or isProtected(child) then return false end
    local name = nameOf(child)
    if not name then return false end
    if isLibDBIcon(name) then return true end
    return self.db.collectOther and maps.IsOtherAddonButton(child, name) or false
end

-- Layout ------------------------------------------------------------------------------------

-- A button (or its data object) can ask to keep its round art. AuroUI's own
-- launcher takes the drawer's flat look.
local function keepsShape(button)
    if nameOf(button) == LAUNCHER then return false end
    if rawget(button, "keepShape") then return true end
    local object = rawget(button, "dataObject")
    return type(object) == "table" and object.keepShape == true
end

local function cellSize() return maps.db.flatButtons and 26 or 32 end

-- The drawer opens away from the screen edge nearest the map.
local function anchorDrawer()
    local drawer, toggle = maps.drawer, maps.toggle
    local _, x, y = Try(maps.Map(), "GetCenter")
    local _, ux, uy = Try(UIParent, "GetCenter")
    x, y, ux, uy = engine.SafeNumber(x), engine.SafeNumber(y), engine.SafeNumber(ux), engine.SafeNumber(uy)
    local known = x and y and ux and uy
    local v = known and y < uy and "BOTTOM" or "TOP"
    local left = known and x < ux
    drawer:ClearAllPoints()
    if left then
        drawer:SetPoint(v .. "LEFT", toggle, v .. "RIGHT", 2, 0)
    else
        drawer:SetPoint(v .. "RIGHT", toggle, (v == "TOP" and "BOTTOM" or "TOP") .. "RIGHT", 0, v == "TOP" and -2 or 2)
    end
end

function maps:LayoutDrawer()
    local drawer = self.drawer
    if not drawer or self.layingOut then return end
    self.layingOut = true
    local size, gap = cellSize(), 4
    local columns = math.max(1, self.db.drawerColumns or 6)
    local shown = 0
    for _, button in ipairs(order) do
        local state = collected[button]
        state.placing = true
        button:ClearAllPoints()
        if button:IsShown() then
            local column, row = shown % columns, math.floor(shown / columns)
            if state.flat then Try(button, "SetSize", size, size) end
            button:SetPoint("TOPLEFT", drawer, "TOPLEFT", gap + column * (size + gap), -(gap + row * (size + gap)))
            Try(button, "SetAlpha", 1)
            shown = shown + 1
        end
        if state.plate then state.plate:SetShown(button:IsShown()) end
        state.placing = nil
    end
    local rows = math.max(1, math.ceil(shown / columns))
    local cols = math.max(1, math.min(shown, columns))
    drawer:SetSize(gap + cols * (size + gap), gap + rows * (size + gap))
    self.shownButtons = shown
    self.toggle:SetShown(self.active and self.db.collectButtons and shown > 0 and not self.yieldTo or false)
    if shown == 0 then drawer:Hide() end
    self.layingOut = nil
end

-- Flat buttons ------------------------------------------------------------------------------
-- LibDBIcon's round border and backdrop go to alpha 0; the icon fills the
-- cell over a flat plate of AuroMaps' own, behind the button.

local function readPoints(region)
    local points = {}
    for i = 1, maps.Number(region, "GetNumPoints", 0) do
        local ok, point, relative, relativePoint, x, y = pcall(region.GetPoint, region, i)
        if ok and engine.SafeString(point) and not engine.IsSecret(relative) then
            points[#points + 1] = { point, relative, engine.SafeString(relativePoint, point), engine.SafeNumber(x, 0),
                engine.SafeNumber(y, 0) }
        end
    end
    return points
end

local function setPoints(region, points)
    Try(region, "ClearAllPoints")
    for _, p in ipairs(points) do Try(region, "SetPoint", p[1], p[2], p[3], p[4], p[5]) end
end

local function flatten(button, state)
    if state.flat or keepsShape(button) then return end
    state.flat = { alphas = {} }
    for _, key in ipairs({ "border", "background" }) do
        local region = rawget(button, key)
        if type(region) == "table" then
            state.flat.alphas[key] = maps.Number(region, "GetAlpha", 1)
            Try(region, "SetAlpha", 0)
        end
    end
    local icon = rawget(button, "icon")
    if type(icon) == "table" and type(icon.ClearAllPoints) == "function" then
        state.flat.iconPoints = readPoints(icon)
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
    end
    if not state.plate then
        local plate = CreateFrame("Frame", nil, maps.drawer)
        maps.handle:SetAppearanceOwner(plate)
        Skin:Flat(plate, "control", "border")
        state.plate = plate
    end
    state.plate:SetAllPoints(button)
    state.plate:SetFrameLevel(maps.drawer:GetFrameLevel() + 1)
    state.plate:Show()
end

local function unflatten(button, state)
    local flat = state.flat
    if state.plate then state.plate:Hide() end
    if not flat then return end
    state.flat = nil
    for key, alpha in pairs(flat.alphas) do Try(rawget(button, key), "SetAlpha", alpha) end
    local icon = rawget(button, "icon")
    if flat.iconPoints and #flat.iconPoints > 0 then setPoints(icon, flat.iconPoints) end
    if state.width > 0 and state.height > 0 then Try(button, "SetSize", state.width, state.height) end
end

-- Tooltips ----------------------------------------------------------------------------------
-- Addon buttons anchor their tooltips beside themselves, which in the drawer
-- covers the map. A shown tooltip moves beside the drawer, on the side away
-- from the map.

local function moveTooltip(button)
    local tooltip, drawer = GameTooltip, maps.drawer
    if not (collected[button] and drawer and tooltip:IsShown() and tooltip:GetOwner() == button) then return end
    local _, x = Try(maps.Map(), "GetCenter")
    local _, ux = Try(UIParent, "GetCenter")
    x, ux = engine.SafeNumber(x), engine.SafeNumber(ux)
    local right = x and ux and x < ux
    tooltip:ClearAllPoints()
    if right then
        tooltip:SetPoint("TOPLEFT", drawer, "TOPRIGHT", 4, 0)
    else
        tooltip:SetPoint("TOPRIGHT", drawer, "TOPLEFT", -4, 0)
    end
end

-- Collect and restore -----------------------------------------------------------------------

local hookedButtons = setmetatable({}, { __mode = "k" })

local function hookButton(button)
    if hookedButtons[button] then return end
    hookedButtons[button] = true
    -- Libraries re-anchor their buttons on drag, shape and visibility changes.
    hooksecurefunc(button, "SetPoint", function(self)
        local state = collected[self]
        if state and not state.placing and maps.active then maps:LayoutDrawer() end
    end)
    if button.HookScript then
        button:HookScript("OnShow", function(self) if collected[self] then maps:LayoutDrawer() end end)
        button:HookScript("OnHide", function(self) if collected[self] then maps:LayoutDrawer() end end)
        button:HookScript("OnEnter", moveTooltip)
    end
    -- LibDBIcon's "show on mouseover" fades buttons when the cursor leaves
    -- the map; collected buttons stay fully visible.
    local fade = rawget(button, "fadeOut")
    if type(fade) == "table" and type(fade.Play) == "function" then
        hooksecurefunc(fade, "Play", function(animation)
            if collected[button] then
                animation:Stop()
                Try(button, "SetAlpha", 1)
            end
        end)
    end
end

local function adopt(button)
    local state = {
        parent = button:GetParent(), points = readPoints(button),
        width = maps.Number(button, "GetWidth", 0), height = maps.Number(button, "GetHeight", 0),
        alpha = maps.Number(button, "GetAlpha", 1),
        libdbicon = isLibDBIcon(nameOf(button) or ""),
    }
    local okStrata, strata = Try(button, "GetFrameStrata")
    state.strata = okStrata and engine.SafeString(strata, nil) or nil
    state.level = maps.Number(button, "GetFrameLevel", nil)
    local okFixedStrata, fixedStrata = Try(button, "IsFrameStrataFixed")
    local okFixedLevel, fixedLevel = Try(button, "IsFrameLevelFixed")
    state.fixedStrata = okFixedStrata and fixedStrata == true
    state.fixedLevel = okFixedLevel and fixedLevel == true
    collected[button] = state
    order[#order + 1] = button
    local drawer = maps.drawer
    state.placing = true
    button:SetParent(drawer)
    -- LibDBIcon fixes its buttons at MEDIUM strata, level 8, which would draw
    -- them under the drawer's background: unlock, raise, fix again.
    Try(button, "SetFixedFrameStrata", false)
    Try(button, "SetFixedFrameLevel", false)
    Try(button, "SetFrameStrata", "DIALOG")
    Try(button, "SetFrameLevel", drawer:GetFrameLevel() + 2)
    Try(button, "SetFixedFrameStrata", true)
    Try(button, "SetFixedFrameLevel", true)
    -- Dragging would only fight the drawer's grid.
    if state.libdbicon then Try(button, "RegisterForDrag") end
    if type(rawget(button, "fadeOut")) == "table" then Try(rawget(button, "fadeOut"), "Stop") end
    state.placing = nil
    if maps.db.flatButtons then flatten(button, state) end
    hookButton(button)
end

-- Gives one button back as it was; LibDBIcon re-places its own.
local function release(button)
    local state = collected[button]
    if not state then return true end
    unflatten(button, state)
    collected[button] = nil
    for i, entry in ipairs(order) do
        if entry == button then table.remove(order, i); break end
    end
    local ok = pcall(function()
        Try(button, "SetFixedFrameStrata", false)
        Try(button, "SetFixedFrameLevel", false)
        button:SetParent(state.parent)
        if state.strata then Try(button, "SetFrameStrata", state.strata) end
        if state.level then Try(button, "SetFrameLevel", state.level) end
        Try(button, "SetFixedFrameStrata", state.fixedStrata)
        Try(button, "SetFixedFrameLevel", state.fixedLevel)
        if state.width > 0 and state.height > 0 then Try(button, "SetSize", state.width, state.height) end
        Try(button, "SetAlpha", state.alpha)
        setPoints(button, state.points)
        if state.libdbicon then Try(button, "RegisterForDrag", "LeftButton") end
    end)
    if state.libdbicon then
        local lib = LibStub and LibStub("LibDBIcon-1.0", true)
        local name = (nameOf(button) or ""):gsub("^LibDBIcon10_", "")
        if lib and type(lib.Refresh) == "function" and type(lib.IsRegistered) == "function"
            and lib:IsRegistered(name) then
            pcall(lib.Refresh, lib, name)
        end
    end
    return ok
end

local function byName(a, b) return (nameOf(a) or "") < (nameOf(b) or "") end

function maps:CollectButtons()
    if not (self.active and self.db.collectButtons and self.drawer) or self.yieldTo then return 0 end
    if InCombatLockdown() then
        self.handle:WhenSafe("collect", function() maps:CollectButtons() end)
        return 0
    end
    local added = 0
    local ok, children = pcall(function() return { maps.Map():GetChildren() } end)
    for _, child in ipairs(ok and children or {}) do
        if self:IsCollectable(child) then
            adopt(child)
            added = added + 1
        end
    end
    if added > 0 then table.sort(order, byName) end
    self:LayoutDrawer()
    return added
end

-- Gives back every collected button (or only those other addons' buttons
-- the rules no longer take). Returns how many refused.
function maps:ReleaseButtons(onlyOther)
    local failed = 0
    for i = #order, 1, -1 do
        local button = order[i]
        if not onlyOther or not collected[button].libdbicon then
            if not release(button) then failed = failed + 1 end
        end
    end
    return failed
end

function maps:FlattenButtons(flat)
    for _, button in ipairs(order) do
        local state = collected[button]
        if flat then flatten(button, state) else unflatten(button, state) end
    end
end

-- Setup and apply ---------------------------------------------------------------------------

local function paintToggle()
    local toggle = maps.toggle
    toggle.lit = maps.drawer:IsShown()
    toggle.Paint(false)
end

local function setupDrawer()
    local toggle = maps.IconButton(nil, "apps", "Addon buttons", function()
        return (maps.shownButtons or 0) .. " collected button(s). Click to show or hide them; Escape closes the drawer."
    end)
    toggle:SetPoint("TOPRIGHT", maps.Map(), "TOPRIGHT", -maps.ICON_INSET, -maps.ICON_INSET)
    local drawer = CreateFrame("Frame", "AuroMapsDrawer", toggle)
    maps.handle:SetAppearanceOwner(drawer)
    drawer:SetFrameStrata("DIALOG")
    Skin:Flat(drawer, "window", "border")
    Skin:Shadow(drawer)
    drawer:Hide()
    drawer:SetScript("OnShow", paintToggle)
    drawer:SetScript("OnHide", paintToggle)
    toggle:SetScript("OnClick", function()
        if not drawer:IsShown() then anchorDrawer() end
        drawer:SetShown(not drawer:IsShown())
    end)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "AuroMapsDrawer") end
    maps.toggle, maps.drawer = toggle, drawer
    anchorDrawer()
    -- New LibDBIcon buttons join the drawer and follow the map's shape.
    local lib = LibStub and LibStub("LibDBIcon-1.0", true)
    if type(lib) == "table" and type(lib.RegisterCallback) == "function" then
        lib.RegisterCallback(maps, "LibDBIcon_IconCreated", function()
            if not maps.active then return end
            maps:CollectButtons()
            if maps.squared then maps:RefreshButtonShape() end
        end)
    end
end

function maps:ApplyButtons(db)
    self.yieldTo = maps.ButtonCollector()
    local on = self.active and db.collectButtons and not self.yieldTo
    if on and not self.drawer and maps.Map() then setupDrawer() end
    if not self.drawer then return end
    if on then
        -- Opting out of other buttons gives those back.
        if not db.collectOther then self:ReleaseButtons(true) end
        self:FlattenButtons(db.flatButtons)
        self:CollectButtons()
        -- Some addons make their buttons a little after login.
        self.handle:After(2, function() if maps.active then maps:CollectButtons() end end)
    else
        local failed = self:ReleaseButtons(false)
        if failed > 0 then
            print("AuroMaps: " .. failed .. " addon button(s) could not be given back; /reload restores them.")
        end
        self.drawer:Hide()
    end
    self:LayoutDrawer()
    self:PlaceToggle()
end

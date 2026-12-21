-- AuroMaps addon compartment: Blizzard's AddOns menu button itself moves into
-- the map's top-right corner with a flat look, so a click
-- opens Blizzard's own menu; or it is faded out; or it makes way for
-- AuroPanel's addon menu. Blizzard keeps the button, its entries and its
-- menu. What AuroMaps changes is recorded here and given back live when the
-- map goes back to Blizzard's.
local _, maps = ...
local engine = AuroEngine
local Layout = engine.Layout
local Media, Skin = engine.Media, engine.Skin
local Try = maps.Try
local unpack = unpack or table.unpack

local function compartment()
    local frame = rawget(_G, "AddonCompartmentFrame")
    if type(frame) == "table" and type(frame.GetParent) == "function" and type(frame.SetParent) == "function" then
        return frame
    end
end

function maps.CompartmentCount()
    local frame = compartment()
    local list = frame and rawget(frame, "registeredAddons")
    return type(list) == "table" and #list or 0
end

-- native (AuroMaps off), show, hide or panel. Panel counts only while
-- AuroPanel shows its addon menu; until then the button stays on the map.
function maps:CompartmentPlacement(db)
    if not self.active or not compartment() then return "native" end
    local mode = db.addonButton
    if mode == "hide" then return "hide" end
    if mode == "panel" and Layout:GetShared("panelAddons") == true then return "panel" end
    return "show"
end

-- The drawer toggle sits beside the skinned compartment.
function maps:PlaceToggle()
    local toggle = self.toggle
    if not toggle then return end
    local frame = compartment()
    local beside = self.compartmentSkinned and frame and frame:IsShown() or false
    toggle:ClearAllPoints()
    toggle:SetPoint("TOPRIGHT", maps.HeaderAnchor(), "TOPRIGHT",
        -(maps.ICON_INSET + (beside and (maps.ICON_SIZE + maps.ICON_GAP) or 0)), -maps.ICON_INSET)
    self:PlaceZone()
end

-- Skin ------------------------------------------------------------------------------------------

local native, placing
local own = setmetatable({}, { __mode = "k" }) -- the flat skin's own textures

local function textOf(frame)
    local text = rawget(frame, "Text")
    if type(text) == "table" and type(text.SetTextColor) == "function" then return text end
end

local function readPoints(region)
    local points = {}
    for i = 1, maps.Number(region, "GetNumPoints", 0) do
        local ok, point, relative, relativePoint, x, y = Try(region, "GetPoint", i)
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

local function place(frame)
    placing = true
    Try(frame, "ClearAllPoints")
    Try(frame, "SetPoint", "TOPRIGHT", maps.HeaderAnchor(), "TOPRIGHT", -maps.ICON_INSET, -maps.ICON_INSET)
    placing = nil
end

local function regions(frame)
    local ok, list = pcall(function() return { frame:GetRegions() } end)
    return ok and list or {}
end

-- Blizzard's round art gives way to the flat fill; its alphas come back later.
local function hideArt(frame)
    for _, region in ipairs(regions(frame)) do
        local ok, kind = Try(region, "GetObjectType")
        if ok and kind == "Texture" and not own[region] then
            if native.alphas[region] == nil then native.alphas[region] = maps.Number(region, "GetAlpha", 1) end
            Try(region, "SetAlpha", 0)
        end
    end
end

local function paint(frame, hover)
    Skin:Flat(frame, hover and "hover" or "control", hover and "accent" or "border")
end

local function showTooltip(frame)
    local count = maps.CompartmentCount()
    local colors = Skin:GetColors(maps.name)
    local accent, muted = colors.accent, colors.muted
    maps.TooltipOwner(frame)
    GameTooltip:SetText("Addons", accent[1], accent[2], accent[3])
    GameTooltip:AddLine(count == 1 and "1 addon has a menu entry." or (count .. " addons have a menu entry."),
        1, 1, 1, true)
    GameTooltip:AddLine("Click: open the addon menu", muted[1], muted[2], muted[3], true)
    GameTooltip:Show()
end

local function hook(frame)
    -- The cluster lays its children out again after Edit Mode and resizes.
    maps.Hook(frame, "SetPoint", "compartmentPoint", function(self)
        if not placing and maps.compartmentSkinned then place(self) end
    end)
    maps.HookScript(frame, "OnEnter", "compartmentEnter", function(self)
        if not maps.compartmentSkinned then return end
        maps:WakeHover()
        paint(self, true)
        showTooltip(self)
    end)
    maps.HookScript(frame, "OnLeave", "compartmentLeave", function(self)
        if not maps.compartmentSkinned then return end
        maps:LeaveHover()
        paint(self, false)
    end)
    maps.HookScript(frame, "OnShow", "compartmentShow", function() maps:PlaceToggle() end)
    maps.HookScript(frame, "OnHide", "compartmentHide", function() maps:PlaceToggle() end)
    -- New entries can arrive late; Blizzard redraws the button for them.
    maps.Hook(frame, "UpdateDisplay", "compartmentDisplay", function(self)
        if maps.compartmentSkinned then hideArt(self) end
    end)
end

local function skin(frame)
    local map = maps.Map()
    if not map then return end
    hook(frame)
    if not native then
        local okStrata, strata = Try(frame, "GetFrameStrata")
        native = {
            parent = frame:GetParent(), points = readPoints(frame), alphas = {},
            width = maps.Number(frame, "GetWidth", 0), height = maps.Number(frame, "GetHeight", 0),
            strata = okStrata and engine.SafeString(strata, nil) or nil,
            level = maps.Number(frame, "GetFrameLevel", nil),
        }
        local text = textOf(frame)
        if text then
            local ok, r, g, b, a = Try(text, "GetTextColor")
            if ok and engine.SafeNumber(r) then native.textColor = { r, g, b, a } end
            local okFont, path, size, flags = Try(text, "GetFont")
            if okFont and engine.SafeString(path) then native.font = { path, size, flags } end
            native.textPoints = readPoints(text)
        end
    end
    maps.compartmentSkinned = true
    maps.handle:SetAppearanceOwner(frame)
    frame:SetParent(map)
    -- Above the zone text, with the other icons on the map.
    Try(frame, "SetFrameLevel", maps.Number(map, "GetFrameLevel", 1) + 5)
    Try(frame, "SetSize", maps.ICON_SIZE, maps.ICON_SIZE)
    place(frame)
    local first = next(own) == nil
    local before = {}
    if first then for _, region in ipairs(regions(frame)) do before[region] = true end end
    paint(frame, false)
    if first then
        for _, region in ipairs(regions(frame)) do if not before[region] then own[region] = true end end
    end
    Skin:SetSurfaceShown(frame, true)
    hideArt(frame)
    local text = textOf(frame)
    if text then
        Try(text, "SetFont", Media:GetFont(nil, maps.name), Media.type.small, "OUTLINE")
        Try(text, "SetTextColor", 1, 1, 1, 1)
        Try(text, "ClearAllPoints")
        Try(text, "SetPoint", "CENTER", frame, "CENTER", 0, 0)
    end
end

local function unskin(frame)
    if not (native and maps.compartmentSkinned) then return end
    maps.compartmentSkinned = nil
    local saved = native
    native = nil
    -- Buttons on mouseover may have faded it.
    Try(frame, "SetAlpha", 1)
    Skin:SetSurfaceShown(frame, false)
    for region, alpha in pairs(saved.alphas) do Try(region, "SetAlpha", alpha) end
    local text = textOf(frame)
    if text then
        if saved.font then Try(text, "SetFont", saved.font[1], saved.font[2], saved.font[3]) end
        if saved.textColor then Try(text, "SetTextColor", unpack(saved.textColor)) end
        if #saved.textPoints > 0 then setPoints(text, saved.textPoints) end
    end
    frame:SetParent(saved.parent)
    if saved.strata then Try(frame, "SetFrameStrata", saved.strata) end
    if saved.level then Try(frame, "SetFrameLevel", saved.level) end
    if saved.width > 0 and saved.height > 0 then Try(frame, "SetSize", saved.width, saved.height) end
    placing = true
    setPoints(frame, saved.points)
    placing = nil
end

-- Apply -----------------------------------------------------------------------------------------

function maps:ApplyCompartment(db)
    -- Tells AuroPanel the menu is wanted there.
    self.handle:Publish("minimapAddons", (self.active and db.addonButton == "panel") and "panel" or nil)
    local placement = self:CompartmentPlacement(db)
    self.compartmentPlacement = placement
    local frame = compartment()
    if frame then
        if placement == "show" then
            self.handle:RestoreBlizzard("compartment")
            skin(frame)
        else
            -- Hidden or handed to AuroPanel: faded where Blizzard keeps it.
            unskin(frame)
            if placement == "native" then
                self.handle:RestoreBlizzard("compartment")
            else
                self.handle:HideBlizzard("compartment")
            end
        end
    end
    self:PlaceToggle()
end
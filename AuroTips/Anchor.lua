-- AuroTips: where GameTooltip shows, and hiding it in combat (EverTips'
-- design). Blizzard's default anchor runs first; AuroTips only places the
-- tooltip again afterwards, through a post-hook, so no Blizzard function is
-- replaced (replacing SetOwner or GameTooltip_SetDefaultAnchor taints secure
-- anchoring, Edit Mode's included). Only the main tooltip on Blizzard's
-- default anchor moves; tooltips other addons place stay where they put them.
-- The fixed position is a layout mover (/auro unlock).
local addonName, tips = ...
local engine = AuroEngine
local IsSecret, SafeNumber, SafeString = engine.IsSecret, engine.SafeNumber, engine.SafeString

tips.anchors = {
    { value = "default", label = "Blizzard's" },
    { value = "cursorWorld", label = "Cursor, for world units" },
    { value = "cursor", label = "Cursor" },
    { value = "screen", label = "Fixed position (layout mover)" },
}
local diagonal = 1 / math.sqrt(2)
local DIRECTIONS = {
    aboveLeft = { "BOTTOMRIGHT", -diagonal, diagonal }, above = { "BOTTOM", 0, 1 },
    aboveRight = { "BOTTOMLEFT", diagonal, diagonal }, left = { "RIGHT", -1, 0 }, right = { "LEFT", 1, 0 },
    belowLeft = { "TOPRIGHT", -diagonal, -diagonal }, below = { "TOP", 0, -1 },
    belowRight = { "TOPLEFT", diagonal, -diagonal },
}
tips.cursorDirections = {
    { value = "automatic", label = "Blizzard's (at the cursor)" },
    { value = "aboveLeft", label = "Above left" }, { value = "above", label = "Above" },
    { value = "aboveRight", label = "Above right" }, { value = "left", label = "Left" },
    { value = "right", label = "Right" }, { value = "belowLeft", label = "Below left" },
    { value = "below", label = "Below" }, { value = "belowRight", label = "Below right" },
}
tips.CURSOR_DISTANCE = { 0, 128 }
tips.combatModes = {
    { value = "never", label = "Never" },
    { value = "world", label = "World units" },
    { value = "units", label = "All units" },
    { value = "all", label = "All tooltips" },
}
tips.modifiers = {
    { value = "shift", label = "Shift" }, { value = "ctrl", label = "Ctrl" }, { value = "alt", label = "Alt" },
    { value = "none", label = "None" },
}
local MODIFIERS = { shift = "IsShiftKeyDown", ctrl = "IsControlKeyDown", alt = "IsAltKeyDown" }
-- Above the bags, as Blizzard's default.
tips.anchorPosition = { point = "BOTTOMRIGHT", x = -100, y = 110 }
tips.ANCHOR_SIZE = { 160, 40 }

local managed   -- the placed tooltip: { tooltip, owner, mode, points, clamped, point, relativePoint, x, y }
local warned = {}

local function warn(key, message)
    if warned[key] then return end
    warned[key] = true
    engine.Log:Warn(addonName, "anchor." .. key, message)
end

local function finite(value)
    value = SafeNumber(value)
    if not value or value == math.huge or value == -math.huge then return end
    return value
end

local function forbidden(frame)
    return type(frame) ~= "table" or not frame.IsForbidden or frame:IsForbidden()
end

local function canMove(tt)
    if forbidden(tt) then return false end
    if InCombatLockdown() and type(tt.IsProtected) == "function" then
        local protected = tt:IsProtected()
        if IsSecret(protected) or protected == true then
            warn("protected", "A protected tooltip cannot move in combat; Blizzard's position stays.")
            return false
        end
    end
    return true
end

-- Blizzard's anchor, so the tooltip goes back where Blizzard put it.
local function capture(tt)
    local count = finite(tt:GetNumPoints())
    local clamped = tt.IsClampedToScreen and tt:IsClampedToScreen()
    if not count or count < 1 or count % 1 ~= 0 or IsSecret(clamped) then
        warn("state", "Blizzard's tooltip position is unreadable; it stays.")
        return
    end
    local points = {}
    for i = 1, count do
        local point, relative, relativePoint, x, y = tt:GetPoint(i)
        if IsSecret(point) or IsSecret(relative) or IsSecret(relativePoint) or type(point) ~= "string"
            or not finite(x) or not finite(y) then
            warn("state", "Blizzard's tooltip position is unreadable; it stays.")
            return
        end
        points[#points + 1] = { point, relative, relativePoint, x, y }
    end
    return { points = points, clamped = clamped == true }
end

local function release(tt, restorePoints)
    local saved = managed
    if not saved or saved.tooltip ~= tt then return end
    if not canMove(tt) then
        saved.pending = true
        if not restorePoints then saved.restore = false elseif saved.restore == nil then saved.restore = true end
        tips.handle:WhenSafe("anchorRestore", function()
            if managed == saved then release(tt, saved.restore) end
        end)
        return
    end
    managed = nil
    if not saved.clamped and tt.SetClampedToScreen then tt:SetClampedToScreen(false) end
    if restorePoints then
        tt:ClearAllPoints()
        for _, point in ipairs(saved.points) do tt:SetPoint(point[1], point[2], point[3], point[4], point[5]) end
    end
end

-- The mode for a tooltip owned by parent; nil keeps Blizzard's.
local function modeFor(parent)
    local db = tips.db
    if not (tips.active and db) then return end
    if IsSecret(parent) then
        warn("owner", "The tooltip's owner is restricted; Blizzard's position stays.")
        return
    end
    local anchor = db.anchor
    if anchor == "screen" then return "screen" end
    if anchor == "cursor" or (anchor == "cursorWorld" and (parent == UIParent or parent == _G.WorldFrame)) then
        return db.cursorDirection == "automatic" and "automatic" or "cursor"
    end
end

-- The point, UIParent's point and offsets for mode; nil keeps Blizzard's.
local function position(tt, mode)
    local db = tips.db
    if mode == "screen" then
        local frame = tips.anchorFrame
        if not frame then return end
        local spot = SafeString(db.anchorPosition and db.anchorPosition.point) or "CENTER"
        return spot, frame, spot, 0, 0
    end
    local scale, root = finite(tt:GetEffectiveScale()), finite(UIParent:GetEffectiveScale())
    if not scale or scale <= 0 or not root or root <= 0 then
        warn("scale", "The tooltip's scale is unreadable; Blizzard's position stays.")
        return
    end
    local spec, distance = DIRECTIONS[db.cursorDirection], finite(db.cursorDistance)
    if not spec or not distance then return end
    if type(GetCursorPosition) ~= "function" then
        warn("cursor", "The cursor position is unavailable; Blizzard's position stays.")
        return
    end
    local ok, x, y = pcall(GetCursorPosition)
    x, y = finite(x), finite(y)
    if not ok or not x or not y then
        warn("cursor", "The cursor position is unavailable; Blizzard's position stays.")
        return
    end
    return spec[1], UIParent, "BOTTOMLEFT", (x + spec[2] * distance * root) / scale,
        (y + spec[3] * distance * root) / scale
end

local function place(tt, point, relative, relativePoint, x, y)
    if managed.point == point and managed.relative == relative and managed.relativePoint == relativePoint
        and managed.x == x and managed.y == y then return end
    tt:ClearAllPoints()
    tt:SetPoint(point, relative, relativePoint, x, y)
    managed.point, managed.relative, managed.relativePoint, managed.x, managed.y = point, relative, relativePoint, x, y
end

local function onDefaultAnchor(tt, parent)
    if tt ~= GameTooltip then return end
    release(tt, false)
    if not tips.active then return end
    local mode = modeFor(parent)
    if not mode or not canMove(tt) then return end
    if mode == "automatic" then
        tt:SetOwner(parent, "ANCHOR_CURSOR")
        return
    end
    local point, relative, relativePoint, x, y = position(tt, mode)
    local saved = point and capture(tt)
    if not saved then
        if mode == "cursor" then tt:SetOwner(parent, "ANCHOR_CURSOR") end
        return
    end
    tt:SetOwner(parent, "ANCHOR_NONE")
    managed = saved
    managed.tooltip, managed.owner, managed.mode = tt, parent, mode
    if not saved.clamped and tt.SetClampedToScreen then tt:SetClampedToScreen(true) end
    place(tt, point, relative, relativePoint, x, y)
end

-- Settings changed: the placed tooltip follows, or goes back to Blizzard's.
function tips:ApplyAnchor()
    self:PlaceAnchorFrame()
    if not managed then return end
    local tt = managed.tooltip
    if managed.pending then return release(tt, managed.restore) end
    local mode = modeFor(managed.owner)
    if not canMove(tt) or not mode or mode == "automatic" then return release(tt, true) end
    local point, relative, relativePoint, x, y = position(tt, mode)
    if not point then return release(tt, true) end
    managed.mode = mode
    place(tt, point, relative, relativePoint, x, y)
end

function tips:IsPlaced(tt) return managed ~= nil and managed.tooltip == (tt or GameTooltip) end

-- The fixed position: an empty frame the layout editor moves.
function tips:PlaceAnchorFrame()
    local on = self.active and self.db.anchor == "screen"
    local frame = self.anchorFrame
    if not on then
        if frame then frame:Hide() end
        return
    end
    if not frame then
        frame = CreateFrame("Frame", "AuroTipsAnchor", UIParent)
        frame:SetSize(self.ANCHOR_SIZE[1], self.ANCHOR_SIZE[2])
        self.anchorFrame = frame
    end
    engine.Layout:Place(frame, self.db.anchorPosition)
    frame:Show()
end

-- Combat -----------------------------------------------------------------------------------------

local function modifierHeld(key)
    local fn = MODIFIERS[key] and _G[MODIFIERS[key]]
    if type(fn) ~= "function" then return false end
    local ok, held = pcall(fn)
    -- A restricted state never reveals the tooltip.
    return ok and not IsSecret(held) and held == true
end

-- World units: tooltips Blizzard owns to UIParent or WorldFrame (mouseover in
-- the 3D world), not unit frames or buttons.
local function worldOwner(tt)
    local owner = type(tt.GetOwner) == "function" and tt:GetOwner()
    return owner ~= nil and not IsSecret(owner) and (owner == UIParent or owner == _G.WorldFrame)
end

function tips:ShouldHideInCombat(tt, unit)
    local db = self.db
    if not (self.active and db) or db.combatHide == "never" or tt ~= GameTooltip then return false end
    if not InCombatLockdown() or modifierHeld(db.combatModifier) then return false end
    if db.combatHide == "all" then return true end
    if not unit then return false end
    return db.combatHide == "units" or worldOwner(tt)
end

local function hideForCombat(tt)
    if forbidden(tt) then return end
    if tips:ShouldHideInCombat(tt, (tips:GetTooltipUnit(tt))) then tt:Hide() end
end
tips.HideForCombat = function(_, tt) hideForCombat(tt) end

-- Installed once; inert while off.
local hooked = false
function tips:InstallAnchorHooks()
    if hooked or forbidden(GameTooltip) then return end
    hooked = true
    if type(GameTooltip_SetDefaultAnchor) == "function" then
        hooksecurefunc("GameTooltip_SetDefaultAnchor", function(tt, parent)
            local ok, failure = pcall(onDefaultAnchor, tt, parent)
            if not ok then geterrorhandler()(failure) end
        end)
        -- A new owner: Blizzard's (or another addon's) anchor until the default anchor runs again.
        hooksecurefunc(GameTooltip, "SetOwner", function(tt) release(tt, false) end)
        GameTooltip:HookScript("OnUpdate", function(tt)
            if managed and managed.tooltip == tt and (managed.pending or managed.mode == "cursor") then
                tips:ApplyAnchor()
            end
        end)
    else
        warn("hook", "Blizzard's tooltip anchor is unavailable; tooltips stay where Blizzard puts them.")
    end
    GameTooltip:HookScript("OnShow", hideForCombat)
end

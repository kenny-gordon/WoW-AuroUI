-- AuroUI's art and the Aurochs theme (experimental).
--
-- The bull's head is AuroUI's icon in every theme: the minimap button, the
-- addon compartment, the settings title bar and the welcome window. The
-- Appearance page's Theme setting picks Flat (the default: plain surfaces, no
-- art) or Aurochs, which adds horn frames round the player, target and focus
-- frames (Horn frames picks their metal, or Off), a faint charging bull
-- behind the settings Overview, and head badges on elite, rare and boss
-- nameplates (AuroPlates).
--
-- Horn frames: each texture is one frame drawn as a bracket opening to the
-- left, the bull's head at its right. HORNS gives, in texture pixels, the
-- opening (top, bottom, and right: the spine's inner edge) and a band of rows
-- above the bottom horn that is only spine. The art scales with the unit
-- frame's height up to MAX_SCALE; a taller frame stretches that band instead,
-- so the head and horns never warp. dev/tools/make-aurochs-media.py makes the
-- textures and prints these numbers.
local _, engine = ...
local Appearance = engine.Appearance

local Theme = {}
engine.Theme = Theme

local MEDIA = "Interface\\AddOns\\AuroEngine\\Media\\Aurochs\\"
Theme.ICON = MEDIA .. "Icon"
Theme.LOGO = MEDIA .. "Logo"
Theme.BACKDROP = MEDIA .. "Backdrop"

local SIZE = 256        -- horn textures are SIZE x SIZE, the art in the top-left corner
local MAX_SCALE = 0.6   -- UI units per texture pixel, at most
local INSET = 2         -- the spine overlaps the unit frame's edge by this much
Theme.BACKDROP_ALPHA = 0.12

Theme.HORNS = {
    gold = { file = "HornsGold", width = 254, height = 218, top = 46, bottom = 172, right = 169,
        bandTop = 149, bandBottom = 161 },
    silver = { file = "HornsSilver", width = 254, height = 219, top = 47, bottom = 173, right = 169,
        bandTop = 150, bandBottom = 161 },
    mixed = { file = "HornsMixed", width = 254, height = 218, top = 46, bottom = 172, right = 169,
        bandTop = 149, bandBottom = 160 },
    ember = { file = "HornsEmber", width = 254, height = 220, top = 54, bottom = 168, right = 164,
        bandTop = 142, bandBottom = 154 },
}

-- Classification badges, 16 x 16 on nameplates and text height on unit
-- frames, in place of + and R, by unit classification (Ken's mapping): gold
-- for elites, silver for rares, silver with gold horns for rare elites, the
-- crowned ember head for world and raid bosses.
Theme.BADGES = {
    elite = MEDIA .. "BadgeGold",
    rare = MEDIA .. "BadgeSilver",
    rareelite = MEDIA .. "BadgeMixed",
    worldboss = MEDIA .. "BadgeEmber",
}
Theme.BADGE_SIZE = 16

Appearance.choices.theme = {
    { value = "flat", label = "Flat" },
    { value = "aurochs", label = "Aurochs" },
}
Appearance.choices.hornFrames = {
    { value = "gold", label = "Gold" },
    { value = "silver", label = "Silver" },
    { value = "mixed", label = "Gold and silver" },
    { value = "ember", label = "Ember" },
    { value = "off", label = "Off" },
}

function Theme:IsAurochs()
    return Appearance:Get(nil, "theme") == "aurochs"
end

-- The horn metal in effect, or nil when no horn frames are drawn.
function Theme:HornColor()
    if not self:IsAurochs() then return end
    local color = Appearance:Get(nil, "hornFrames")
    if self.HORNS[color] then return color end
end

-- The badge texture for a unit classification ("elite", "rare", "rareelite",
-- "worldboss"; "boss" for a ?? level), or nil: none in Flat, or for others.
function Theme:Badge(classification)
    if not self:IsAurochs() or type(classification) ~= "string" then return end
    if classification == "boss" then classification = "worldboss" end
    return self.BADGES[classification]
end

-- The pieces' places for a frame of height h: { texture top, texture bottom,
-- height in UI units } from top to bottom, the scale, and the art's width.
function Theme:HornPieces(color, h)
    local art = self.HORNS[color]
    local opening = art.bottom - art.top
    local scale = math.min(h / opening, MAX_SCALE)
    local stretch = math.max(0, h - opening * scale)
    return {
        { 0, art.bandTop, art.bandTop * scale },
        { art.bandTop, art.bandBottom, (art.bandBottom - art.bandTop) * scale + stretch },
        { art.bandBottom, art.height, (art.height - art.bandBottom) * scale },
    }, scale, art.width * scale
end

local function layout(horns)
    local frame, art = horns:GetParent(), Theme.HORNS[horns.color]
    local width, height = frame:GetWidth(), frame:GetHeight()
    if not (art and width and height and width > 0 and height > 0) then return end
    local pieces, scale, artWidth = Theme:HornPieces(horns.color, height)
    local left = horns.side == "LEFT" and (INSET - (art.width - art.right) * scale)
        or (width - INSET - art.right * scale)
    local x0, x1 = 0, art.width / SIZE
    if horns.side == "LEFT" then x0, x1 = x1, x0 end
    local y = art.top * scale
    for i, piece in ipairs(pieces) do
        local texture = horns.pieces[i]
        texture:SetTexture(MEDIA .. art.file)
        texture:SetTexCoord(x0, x1, piece[1] / SIZE, piece[2] / SIZE)
        texture:ClearAllPoints()
        texture:SetPoint("TOPLEFT", frame, "TOPLEFT", left, y)
        texture:SetSize(artWidth, math.max(piece[3], 0.01))
        y = y - piece[3]
    end
end

local framed = setmetatable({}, { __mode = "k" })   -- frame -> side
local hornsOf = setmetatable({}, { __mode = "k" })  -- frame -> its horns

-- Puts horn frames round frame (an AuroUI unit frame) with the bull's head
-- on side ("LEFT" or "RIGHT", the frame's outer side), or takes them away
-- (side nil). They follow the theme from then on. Returns true when drawn.
function Theme:SetHorns(frame, side)
    framed[frame] = side
    local horns = hornsOf[frame]
    local color = side and self:HornColor()
    if not color then
        if horns then horns:Hide() end
        return false
    end
    if not horns then
        horns = CreateFrame("Frame", nil, frame)
        horns:SetAllPoints(frame)
        horns:SetFrameLevel(frame:GetFrameLevel() + 2)
        horns.pieces = {}
        for i = 1, 3 do horns.pieces[i] = horns:CreateTexture(nil, "ARTWORK") end
        hornsOf[frame] = horns
        frame:HookScript("OnSizeChanged", function(self)
            if horns:IsShown() then layout(horns) end
        end)
    end
    horns.color, horns.side = color, side
    layout(horns)
    horns:Show()
    return true
end

-- frame's horn frames, once SetHorns has drawn them (for /auro checks and tests).
function Theme:GetHorns(frame) return hornsOf[frame] end

-- The Overview's faint bull: a texture on parent, in its bottom-right corner,
-- as tall as parent; shown only in the Aurochs theme.
local backdrops = setmetatable({}, { __mode = "k" })

local function sizeBackdrop(texture)
    local parent = texture:GetParent()
    local height = parent:GetHeight()
    if height and height > 0 then texture:SetSize(height, height) end
end

function Theme:AddBackdrop(parent)
    local texture = parent:CreateTexture(nil, "BACKGROUND", nil, -7)
    texture:SetTexture(self.BACKDROP)
    texture:SetPoint("BOTTOMRIGHT")
    texture:SetAlpha(self.BACKDROP_ALPHA)
    parent:HookScript("OnSizeChanged", function() sizeBackdrop(texture) end)
    sizeBackdrop(texture)
    backdrops[texture] = true
    texture:SetShown(self:IsAurochs())
    return texture
end

function Theme:Refresh()
    for frame, side in pairs(framed) do self:SetHorns(frame, side) end
    local aurochs = self:IsAurochs()
    for texture in pairs(backdrops) do texture:SetShown(aurochs) end
end

engine:On("AppearanceChanged", function(owner) if owner == nil then Theme:Refresh() end end)
engine:On("ProfileChanged", function() Theme:Refresh() end)

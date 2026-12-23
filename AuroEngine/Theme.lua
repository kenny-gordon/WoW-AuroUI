-- AuroUI's art and the Aurochs theme (experimental).
--
-- The bull's head is AuroUI's icon in every theme: the minimap button, the
-- addon compartment, the settings title bar and the welcome window. The
-- Appearance page's Theme setting picks Aurochs (the default) or Flat (plain
-- surfaces, no art). Aurochs adds horn frames round the player, target and focus
-- frames (Horn frames picks their metal, or Off), a faint charging bull
-- behind every settings page, and head badges on elite, rare and boss
-- nameplates (AuroPlates).
--
-- Horn frames: each texture is one frame, the bull's head at its right, one
-- horn running left along the top and the neck running down to a capped end.
-- HORNS gives, in texture pixels, the opening (top: under the horn; bottom:
-- the neck's end; right: the neck's inner edge). The art keeps its shape: it
-- scales with the unit frame's height, up to MAX_SCALE, and a taller frame
-- gets it centred on its outer edge, never stretched. Nothing hangs below the
-- frame's bottom edge (the aura row). dev/tools/make-aurochs-media.py makes
-- the textures and prints these numbers.
local _, engine = ...
local Appearance = engine.Appearance

local Theme = {}
engine.Theme = Theme

local MEDIA = "Interface\\AddOns\\AuroEngine\\Media\\Aurochs\\"
Theme.ICON = MEDIA .. "Icon"
Theme.LOGO = MEDIA .. "Logo"
Theme.BACKDROP = MEDIA .. "Backdrop"
-- The AuroUI wordmark (bull and name), WORDMARK_WIDTH x 128 of a 512 x 128 texture.
Theme.WORDMARK = MEDIA .. "Wordmark"
-- The dark bull behind empty action buttons, and how faint it is.
Theme.SLOT = MEDIA .. "Slot"
Theme.SLOT_ALPHA = 0.35
Theme.WORDMARK_WIDTH = 399

local SIZE = 256        -- horn textures are SIZE x SIZE, the art in the top-left corner
local MAX_SCALE = 0.9   -- UI units per texture pixel, at most
local INSET = 2         -- the spine overlaps the unit frame's edge by this much
Theme.BACKDROP_ALPHA = 0.12

Theme.HORNS = {
    iron = { file = "HornsIron", width = 251, height = 208, top = 46, bottom = 208, right = 161 },
    gold = { file = "HornsGold", width = 251, height = 208, top = 47, bottom = 208, right = 161 },
    silver = { file = "HornsSilver", width = 252, height = 208, top = 47, bottom = 208, right = 161 },
    mixed = { file = "HornsMixed", width = 251, height = 207, top = 46, bottom = 207, right = 162 },
    ember = { file = "HornsEmber", width = 251, height = 214, top = 51, bottom = 214, right = 158 },
}
-- Horn frames "Match the unit" (the default): iron for ordinary units and the
-- player, the badge's metal for elites, rares, rare elites and bosses.
Theme.HORNS_BY_KIND = { normal = "iron", elite = "gold", rare = "silver", rareelite = "mixed", boss = "ember" }
-- Which unit kinds get horns (Appearance keys), and which frames.
local KIND_KEYS = { normal = "hornNormal", elite = "hornElite", rare = "hornRare", rareelite = "hornRareElite",
    boss = "hornBoss" }
local FRAME_KEYS = { player = "hornPlayer", target = "hornTarget", focus = "hornFocus" }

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
-- Nameplates: the frame's head and neck, facing left, its neck joining the
-- bar's left end, in the same metals.
Theme.PLATE_HEADS = {
    elite = MEDIA .. "PlateGold",
    rare = MEDIA .. "PlateSilver",
    rareelite = MEDIA .. "PlateMixed",
    worldboss = MEDIA .. "PlateEmber",
}
-- Square portrait borders, BORDER_SIZE x BORDER_SIZE; opening is the hole's
-- side in texture pixels. The ring is centred on the portrait's edge.
Theme.BORDERS = {
    iron = { file = "BorderIron", opening = 106 },
    gold = { file = "BorderGold", opening = 105 },
    silver = { file = "BorderSilver", opening = 105 },
    mixed = { file = "BorderMixed", opening = 106 },
    ember = { file = "BorderEmber", opening = 99 },
}
local BORDER_SIZE = 128
local BORDER_ALPHA = 0.7   -- subtle: a frame, not a feature
Theme.PLATE_HEAD_SIZE = 28   -- at most; nameplates size it to their bar
-- Aurochs nameplates: a little taller, with a fine iron edge (pixels).
Theme.PLATE_EXTRA_HEIGHT = 2
Theme.PLATE_EXTRA_WIDTH = 20  -- room for the name beside the level and head
Theme.PLATE_EDGE_WIDTH = 1

Appearance.choices.theme = {
    { value = "flat", label = "Flat" },
    { value = "aurochs", label = "Aurochs" },
}
Appearance.choices.hornFrames = {
    { value = "auto", label = "Match the unit (iron; gold, silver or ember for elites, rares and bosses)" },
    { value = "iron", label = "Iron" },
    { value = "gold", label = "Gold" },
    { value = "silver", label = "Silver" },
    { value = "mixed", label = "Gold and silver" },
    { value = "ember", label = "Ember" },
    { value = "off", label = "Off" },
}

function Theme:IsAurochs()
    return Appearance:Get(nil, "theme") == "aurochs"
end

-- The unit's kind: "boss" (world boss or ?? level), "rareelite", "rare",
-- "elite" or "normal" (also players, and anything unreadable).
function Theme:UnitKind(unit)
    if type(unit) ~= "string" then return "normal" end
    local level = type(UnitLevel) == "function" and engine.SafeNumber(select(2, pcall(UnitLevel, unit)))
    if level and level < 0 then return "boss" end
    local classification = type(UnitClassification) == "function"
        and engine.SafeString(select(2, pcall(UnitClassification, unit)), nil)
    if classification == "worldboss" then return "boss" end
    return KIND_KEYS[classification] and classification or "normal"
end

-- The horn metal for which frame ("player", "target" or "focus") showing
-- unit, or nil when it gets none: Flat, Horn frames Off, that frame turned
-- off, or (target and focus) that unit kind turned off. The player frame
-- has its own switch whatever its kind.
function Theme:HornColor(which, unit)
    if not self:IsAurochs() then return end
    local style = Appearance:Get(nil, "hornFrames")
    local key = FRAME_KEYS[which]
    if style == "off" or not (key and Appearance:Get(nil, key)) then return end
    local kind = which == "player" and "normal" or self:UnitKind(unit)
    if which ~= "player" and not Appearance:Get(nil, KIND_KEYS[kind]) then return end
    if style == "auto" then return self.HORNS_BY_KIND[kind] end
    if self.HORNS[style] then return style end
end

-- The badge texture for a unit classification ("elite", "rare", "rareelite",
-- "worldboss"; "boss" for a ?? level), or nil: none in Flat, or for others.
function Theme:Badge(classification)
    if not (self:IsAurochs() and Appearance:Get(nil, "badgeUnitFrames")) or type(classification) ~= "string" then
        return
    end
    if classification == "boss" then classification = "worldboss" end
    return self.BADGES[classification]
end

-- The portrait border's metal for unit (the player in iron), or nil: none in
-- Flat, with the switch off, or with horns off (Horn frames Off).
function Theme:BorderColor(unit)
    if not (self:IsAurochs() and Appearance:Get(nil, "portraitBorders")) then return end
    local style = Appearance:Get(nil, "hornFrames")
    if style == "off" then return end
    if self.BORDERS[style] then return style end
    local isPlayer = false
    pcall(function() isPlayer = unit ~= nil and UnitIsUnit(unit, "player") == true end)
    return self.HORNS_BY_KIND[isPlayer and "normal" or self:UnitKind(unit)]
end

-- The texture for empty action buttons and bag slots, or nil: none in Flat or with the
-- switch off.
function Theme:SlotArt()
    if self:IsAurochs() and Appearance:Get(nil, "slotArt") then return self.SLOT end
end

-- The nameplate head for a classification (as Badge), or nil.
function Theme:PlateHead(classification)
    if not (self:IsAurochs() and Appearance:Get(nil, "badgeNameplates")) or type(classification) ~= "string" then
        return
    end
    if classification == "boss" then classification = "worldboss" end
    return self.PLATE_HEADS[classification]
end

-- The pieces' places for a frame of height h: { texture top, texture bottom,
-- height in UI units } (one: the art down to the opening's bottom), the
-- scale, the art's width, and the
-- opening's top below the frame's top (0 unless the frame is taller than the
-- art at MAX_SCALE).
function Theme:HornPieces(color, h)
    local art = self.HORNS[color]
    local opening = art.bottom - art.top
    local scale = math.min(h / opening, MAX_SCALE)
    return {
        { 0, art.bottom, art.bottom * scale },
    }, scale, art.width * scale, (h - opening * scale) / 2
end

local function layout(horns)
    local frame, art = horns:GetParent(), Theme.HORNS[horns.color]
    local width, height = frame:GetWidth(), frame:GetHeight()
    if not (art and width and height and width > 0 and height > 0) then return end
    local pieces, scale, artWidth, offset = Theme:HornPieces(horns.color, height)
    local left = horns.side == "LEFT" and (INSET - (art.width - art.right) * scale)
        or (width - INSET - art.right * scale)
    local x0, x1 = 0, art.width / SIZE
    if horns.side == "LEFT" then x0, x1 = x1, x0 end
    local y = art.top * scale - offset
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
local whichOf = setmetatable({}, { __mode = "k" })  -- frame -> "player", "target" or "focus"
local hornsOf = setmetatable({}, { __mode = "k" })  -- frame -> its horns

-- Puts horn frames round frame (an AuroUI unit frame: which is "player",
-- "target" or "focus") with the bull's head on side ("LEFT" or "RIGHT", the
-- frame's outer side), or takes them away (side nil). They follow the theme,
-- the settings and the unit's kind from then on. Returns true when drawn.
function Theme:SetHorns(frame, side, which)
    framed[frame] = side
    whichOf[frame] = which or whichOf[frame]
    local horns = hornsOf[frame]
    local color = side and self:HornColor(whichOf[frame], frame.unit)
    if not color then
        if horns then horns:Hide() end
        self:UpdateBorder(frame)
        self:UpdateEdge(frame)
        return false
    end
    if not horns then
        horns = CreateFrame("Frame", nil, frame)
        horns:SetAllPoints(frame)
        horns:SetFrameLevel(frame:GetFrameLevel() + 2)
        horns.pieces = {}
        horns.pieces[1] = horns:CreateTexture(nil, "ARTWORK")
        hornsOf[frame] = horns
        frame:HookScript("OnSizeChanged", function(self)
            if horns:IsShown() then layout(horns) end
        end)
    end
    if horns.color ~= color or horns.side ~= side or not horns:IsShown() then
        horns.color, horns.side = color, side
        layout(horns)
        horns:Show()
    end
    self:UpdateBorder(frame)
    self:UpdateEdge(frame)
    return true
end

-- Whether frame wears horns for its unit now (decided afresh, so callers
-- need not wait for SetHorns).
function Theme:HasHorns(frame)
    return framed[frame] ~= nil and self:HornColor(whichOf[frame], frame.unit) ~= nil
end

-- After a unit frame's unit or classification changed: its horns follow.
function Theme:UpdateHorns(frame)
    local side = framed[frame]
    if side then self:SetHorns(frame, side) end
end

-- frame's horn frames, once SetHorns has drawn them (for /auro checks and tests).
function Theme:GetHorns(frame) return hornsOf[frame] end

-- A unit frame's portrait border (frame.portrait, as AuroEngine's UnitFrame
-- draws it): shown in the unit's metal while the portrait is, unless the
-- frame's horns are showing.
local bordersOf = setmetatable({}, { __mode = "k" })

function Theme:UpdateBorder(frame)
    local portrait, border = frame.portrait, bordersOf[frame]
    local horns = hornsOf[frame]
    local color = portrait and portrait:IsShown() and not (horns and horns:IsShown()) and not self:HasHorns(frame)
        and self:BorderColor(frame.unit)
    if not color then
        if border then border:Hide() end
        return false
    end
    if not border then
        local holder = CreateFrame("Frame", nil, frame)
        holder:SetAllPoints(frame)
        holder:SetFrameLevel(frame:GetFrameLevel() + 2)
        border = holder:CreateTexture(nil, "ARTWORK")
        bordersOf[frame] = border
    end
    local art = self.BORDERS[color]
    local side = portrait:GetHeight() or 0
    local pad = side * (BORDER_SIZE - art.opening) / (2 * (BORDER_SIZE + art.opening))
    border:SetTexture(MEDIA .. art.file)
    border:SetAlpha(BORDER_ALPHA)
    border:ClearAllPoints()
    border:SetPoint("TOPLEFT", portrait, "TOPLEFT", -pad, pad)
    border:SetPoint("BOTTOMRIGHT", portrait, "BOTTOMRIGHT", pad, -pad)
    -- The ring (about 11 of the art's 128 pixels) less what hangs outside.
    border.inset = math.max(0, (side + 2 * pad) * 11 / BORDER_SIZE - pad)
    border:Show()
    return true
end

-- Iron edges: every AuroUI unit frame without horns gets an iron rim drawn
-- in whole screen pixels, so it stays crisp at any UI scale: a black outer
-- line, then iron (lit on the top and left, shaded on the bottom and right)
-- down to the frame's own black border. Painted rings stretched this thin
-- blur to a pale smear, so the rim takes the iron's colours, not its art.
local edgesOf = setmetatable({}, { __mode = "k" })
local EDGE_WIDTH = 2        -- iron pixels on unit frames; nameplates pass 1
Theme.IRON_LIGHT = { 0.42, 0.37, 0.33, 1 }
Theme.IRON_DARK = { 0.25, 0.215, 0.19, 1 }
Theme.EDGE_LINE = { 0, 0, 0, 0.9 }

local function crisp(texture)
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
    if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
    return texture
end

-- Places one ring of four lines, `inner` to `outer` pixels outside frame.
local function placeRing(holder, ring, inner, outer)
    local frame = holder:GetParent()
    local i, o = engine.Pixel:Px(inner, frame), engine.Pixel:Px(outer, frame)
    local top, bottom, left, right = ring[1], ring[2], ring[3], ring[4]
    for _, line in ipairs(ring) do line:ClearAllPoints() end
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", -o, o)
    top:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", o, i)
    bottom:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -o, -i)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", o, -o)
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", -o, i)
    left:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", -i, -i)
    right:SetPoint("TOPLEFT", frame, "TOPRIGHT", i, i)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", o, -i)
end

local function layoutEdge(holder)
    placeRing(holder, holder.iron, 0, holder.width)
    placeRing(holder, holder.line, holder.width, holder.width + 1)
end

-- Paints the iron ring: its own colour (a target or highlight) or the iron.
local function paintEdge(holder)
    local c = holder.tint
    for side, texture in ipairs(holder.iron) do
        local shade = c or (side == 1 or side == 3) and Theme.IRON_LIGHT or Theme.IRON_DARK
        texture:SetColorTexture(shade[1], shade[2], shade[3], shade[4] or 1)
    end
end

local function buildEdge(frame, width)
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetAllPoints(frame)
    holder:SetFrameLevel(frame:GetFrameLevel() + 1)
    holder.width, holder.tint = width, false
    holder.iron, holder.line, holder.pieces = {}, {}, {}
    for side = 1, 4 do
        holder.iron[side] = crisp(holder:CreateTexture(nil, "ARTWORK"))
        holder.line[side] = crisp(holder:CreateTexture(nil, "ARTWORK"))
        local c = Theme.EDGE_LINE
        holder.line[side]:SetColorTexture(c[1], c[2], c[3], c[4])
        holder.pieces[#holder.pieces + 1] = holder.iron[side]
        holder.pieces[#holder.pieces + 1] = holder.line[side]
    end
    paintEdge(holder)
    layoutEdge(holder)
    return holder
end

-- Shows or hides frame's iron edge: on in the Aurochs theme with Iron edges
-- on, unless the frame wears horns.
function Theme:UpdateEdge(frame)
    return self:SetEdge(frame, not self:HasHorns(frame))
end

-- Iron edges are on: the Aurochs theme with Iron edges switched on.
function Theme:EdgesOn()
    return self:IsAurochs() and Appearance:Get(nil, "ironEdges") == true
end

-- Draws (wanted and EdgesOn) or hides frame's iron edge; width is the iron's
-- thickness in screen pixels (default 2, unit frames; nameplates pass 1).
function Theme:SetEdge(frame, wanted, width)
    local edge = edgesOf[frame]
    if not (wanted and self:EdgesOn()) then
        if edge then edge:Hide() end
        return false
    end
    if not edge then
        edge = buildEdge(frame, width or EDGE_WIDTH)
        edgesOf[frame] = edge
    elseif width and width ~= edge.width then
        edge.width = width
        layoutEdge(edge)
    end
    edge:Show()
    return true
end

-- Panels that wear the iron rim whenever iron edges are on (the raid tools,
-- the settings and tool windows): one call, and the theme keeps it current.
local rimmed = setmetatable({}, { __mode = "k" })

function Theme:Rim(frame, width)
    rimmed[frame] = width or 1
    return self:SetEdge(frame, true, rimmed[frame])
end

-- Takes a panel's rim off for good (a layout box with its border off).
function Theme:Unrim(frame)
    rimmed[frame] = nil
    return self:SetEdge(frame, false)
end

-- Tints frame's iron (r, g, b: a target's gold) or gives it back (nil).
function Theme:SetEdgeColor(frame, r, g, b)
    local edge = edgesOf[frame]
    if not edge then return end
    edge.tint = r and { r, g, b, 1 } or false
    paintEdge(edge)
end

-- How far frame's iron edge reaches past its sides (0 when none shows), so
-- what hangs below a frame (auras, the detail row) clears it.
function Theme:EdgeRoom(frame)
    local edge = edgesOf[frame]
    if not (edge and edge:IsShown()) then return 0 end
    return engine.Pixel:Px(edge.width + 1, frame)
end

-- How far a portrait border reaches into the portrait (0 when none shows),
-- so the level badge sits inside the ring, not on it.
function Theme:BorderInset(frame)
    local border = bordersOf[frame]
    return border and border:IsShown() and border.inset or 0
end

-- frame's iron edge, once drawn (for tests).
function Theme:GetEdge(frame) return edgesOf[frame] end

-- frame's portrait border, once drawn (for tests).
function Theme:GetBorder(frame) return bordersOf[frame] end

-- The Overview's faint bull: a texture on parent, in its bottom-right corner,
-- as tall as parent; shown in every theme unless switched off.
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
    texture:SetShown(self:ShowsBackdrop())
    return texture
end

-- The settings bull is brand, not theme: it shows in every theme unless
-- switched off.
function Theme:ShowsBackdrop()
    return Appearance:Get(nil, "settingsBull") == true
end

function Theme:Refresh()
    for frame, side in pairs(framed) do self:SetHorns(frame, side) end
    for frame in pairs(bordersOf) do self:UpdateBorder(frame) end
    for frame in pairs(edgesOf) do
        -- Unit frames here; nameplates restyle themselves (AuroPlates).
        if engine.UnitFrame and engine.UnitFrame.all[frame] then self:UpdateEdge(frame) end
    end
    for frame, width in pairs(rimmed) do self:SetEdge(frame, true, width) end
    local shown = self:ShowsBackdrop()
    for texture in pairs(backdrops) do texture:SetShown(shown) end
end

engine:On("AppearanceChanged", function(owner) if owner == nil then Theme:Refresh() end end)
engine:On("ProfileChanged", function() Theme:Refresh() end)
engine:On("ScaleChanged", function() for _, edge in pairs(edgesOf) do layoutEdge(edge) end end)

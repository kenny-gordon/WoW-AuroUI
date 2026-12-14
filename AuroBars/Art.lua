-- Blizzard's bar art in the Classic and Modern layouts (layout milestone L4):
-- the main bar's frame, the dividers between its buttons, the page arrows
-- and number, and the gryphon (or wyvern) end caps, drawn from the client's
-- atlases on AuroBars' own frames around bar 1. Blizzard's own art frames
-- stay parked with their bar: AuroBars never shows, moves or calls methods
-- on them or on Blizzard's bar mixins (Docs/Reviews/Layouts-2026-12.md, R1).
-- Geometry: Blizzard_ActionBar (MainActionBar.xml, MainMenuBarEndCaps.xml)
-- and the end caps' spots in Blizzard_EditMode's presets.
--
-- Every change here waits for combat to end (ApplyNow).
local _, bars = ...
local engine = AuroEngine
local Media = engine.Media
local SafeNumber, IsSecret = engine.SafeNumber, engine.IsSecret

local FRAME_ATLAS = "UI-HUD-ActionBar-Frame"
local DIVIDER_KIT = "ui-hud-actionbar-frame-divider"
local DIVIDER_WIDTH = 12
local CAP_WIDTH, CAP_HEIGHT = 154, 95
local CAPS = {
    Alliance = { "ui-hud-actionbar-gryphon-left", "ui-hud-actionbar-gryphon-right" },
    Horde = { "ui-hud-actionbar-wyvern-left", "ui-hud-actionbar-wyvern-right" },
}
local ARROWS = {
    { key = "up", action = "increment", y = 10, kit = "ui-hud-actionbar-pageuparrow" },
    { key = "down", action = "decrement", y = -10, kit = "ui-hud-actionbar-pagedownarrow" },
}

-- The first atlas the client knows.
local function pick(...)
    for i = 1, select("#", ...) do
        local atlas = select(i, ...)
        if Media:HasAtlas(atlas) then return atlas end
    end
end

local function setAtlas(texture, atlas, useSize)
    if atlas then
        texture:SetAtlas(atlas, useSize)
        texture:Show()
    else
        texture:Hide()
    end
end

local art -- { frame, border, dividers, page, text, arrows, caps, left, right }

-- A divider is the kit's three slices: top and bottom ends, a tiled middle.
local function newDivider(parent)
    local divider = CreateFrame("Frame", nil, parent)
    divider:SetWidth(DIVIDER_WIDTH)
    local top = divider:CreateTexture(nil, "BORDER")
    setAtlas(top, pick(DIVIDER_KIT .. "-top"), true)
    top:SetPoint("TOP")
    local bottom = divider:CreateTexture(nil, "BORDER")
    setAtlas(bottom, pick(DIVIDER_KIT .. "-bottom"), true)
    bottom:SetPoint("BOTTOM")
    local middle = divider:CreateTexture(nil, "BORDER")
    setAtlas(middle, pick("!" .. DIVIDER_KIT .. "-mid", DIVIDER_KIT .. "-mid", "!" .. DIVIDER_KIT .. "-middle"))
    middle:SetPoint("TOP", top, "BOTTOM")
    middle:SetPoint("BOTTOM", bottom, "TOP")
    middle:SetWidth(DIVIDER_WIDTH)
    divider.top, divider.middle, divider.bottom = top, middle, bottom
    return divider
end

local function newArrow(parent, info)
    local button = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    button:SetSize(17, 14)
    button:SetPoint("CENTER", parent, "CENTER", 0, info.y)
    button:RegisterForClicks("AnyUp", "AnyDown")
    -- Blizzard's own secure page change (SecureTemplates' "actionbar" type).
    button:SetAttribute("type", "actionbar")
    button:SetAttribute("action", info.action)
    for _, state in ipairs({ { "SetNormalAtlas", "-up" }, { "SetPushedAtlas", "-down" },
        { "SetDisabledAtlas", "-disabled" }, { "SetHighlightAtlas", "-mouseover" } }) do
        if type(button[state[1]]) == "function" then button[state[1]](button, info.kit .. state[2]) end
    end
    return button
end

local function create(header)
    art = { dividers = {}, arrows = {} }
    local frame = CreateFrame("Frame", nil, header)
    frame:SetAllPoints(header)
    art.frame = frame
    local border = frame:CreateTexture(nil, "BACKGROUND", nil, -3)
    border:SetPoint("TOPLEFT", header, "TOPLEFT", -6, 6)
    border:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 4, -5)
    art.border = border

    local page = CreateFrame("Frame", nil, frame)
    page:SetSize(17, 34)
    page:SetPoint("BOTTOMRIGHT", header, "BOTTOMLEFT", -4, 9)
    art.page = page
    local text = page:CreateFontString(nil, "OVERLAY")
    Media:SetFixedFont(text, 12, "", nil, true)
    text:SetTextColor(1, 0.82, 0)
    text:SetSize(17, 10)
    text:SetPoint("CENTER", page, "CENTER", -1, 0)
    text:SetJustifyH("CENTER")
    art.text = text
    for _, info in ipairs(ARROWS) do art.arrows[info.key] = newArrow(page, info) end

    -- Above the buttons, as Blizzard's end caps are.
    local caps = CreateFrame("Frame", nil, frame)
    caps:SetAllPoints(header)
    art.caps = caps
    for _, side in ipairs({ "left", "right" }) do
        local cap = CreateFrame("Frame", nil, caps)
        cap:SetSize(CAP_WIDTH, CAP_HEIGHT)
        cap.texture = cap:CreateTexture(nil, "OVERLAY", nil, 5)
        cap.texture:SetAllPoints(cap)
        art[side] = cap
    end
end

local function hideArt()
    if art then art.frame:Hide() end
end

-- Dividers between bar 1's buttons, from its grid: one row of buttons with
-- Blizzard's spacing, as Blizzard draws them.
local function layoutDividers(key)
    local _, _, perRow, size, pad = bars:Footprint(key)
    local count = bars:ButtonCount(key)
    local wanted = (perRow and perRow == count and pad <= 2) and count - 1 or 0
    local header = bars.list[key].header
    for i = 1, wanted do
        local divider = art.dividers[i] or newDivider(art.frame)
        art.dividers[i] = divider
        local x = i * (size + pad) + 5
        divider:ClearAllPoints()
        divider:SetPoint("TOPRIGHT", header, "TOPLEFT", x, 0)
        divider:SetPoint("BOTTOMRIGHT", header, "BOTTOMLEFT", x, 0)
        divider:Show()
    end
    for i = wanted + 1, #art.dividers do art.dividers[i]:Hide() end
    art.shownDividers = wanted
end

local function faction()
    if type(UnitFactionGroup) ~= "function" then return nil end
    local ok, group = pcall(UnitFactionGroup, "player")
    if ok and not IsSecret(group) then return group end
end

local function layoutCaps(header)
    local atlases = CAPS[faction() or ""]
    local left = atlases and pick(atlases[1])
    local right = atlases and pick(atlases[2])
    art.caps:SetFrameLevel(SafeNumber(header:GetFrameLevel(), 1) + 20)
    local cap = art.left
    cap:ClearAllPoints()
    cap:SetPoint("RIGHT", header, "LEFT", 30, 5)
    setAtlas(cap.texture, left)
    cap:SetShown(left ~= nil)
    cap = art.right
    cap:ClearAllPoints()
    local bags = bars:IsShownBar("bags") and bars:FrameOf("bags")
    if bags then
        cap:SetPoint("LEFT", bags, "RIGHT", -30, 5)
    else
        cap:SetPoint("LEFT", header, "RIGHT", -30, 5)
    end
    setAtlas(cap.texture, right)
    cap:SetShown(right ~= nil)
end

-- Bar 1's page in the page number.
function bars:UpdateArtPage()
    if not (art and art.frame:IsShown()) then return end
    local page = 1
    if type(GetActionBarPage) == "function" then
        local ok, value = pcall(GetActionBarPage)
        if ok then page = SafeNumber(value, 1) end
    end
    art.text:SetText(tostring(page))
end

-- Shows the art around bar 1 in the Blizzard style, hides it otherwise. Out
-- of combat (ApplyNow), after the bars are laid out and placed.
function bars:ApplyArt()
    local bar = self.list["1"]
    if not (self:Style() == "blizzard" and self.active and not self.released and bar and bar.adopted) then
        return hideArt()
    end
    local header = bar.header
    if not art then create(header) end
    art.frame:SetFrameLevel(SafeNumber(header:GetFrameLevel(), 1))
    setAtlas(art.border, pick(FRAME_ATLAS))
    layoutDividers("1")
    layoutCaps(header)
    art.frame:Show()
    self:UpdateArtPage()
end

bars.ArtFrames = function() return art end

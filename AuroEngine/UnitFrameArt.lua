-- Blizzard's unit frame art (layout milestone L5), a style of the engine
-- builder (UnitFrame.lua): in the Classic and Modern layouts a module gives a
-- frame the "art" option (player, target, tot or party) and the frame draws
-- Blizzard's portrait frame, bar textures, name and level from the client's
-- atlases, at Blizzard's size. Only the frame's own regions change; Blizzard's
-- unit frames are never touched. Without the option the flat look comes back
-- as it was. Geometry: Blizzard_UnitFrame (PlayerFrame, TargetFrame,
-- PartyMemberFrame), Camelot over Mainline.
local _, engine = ...
local UnitFrame = engine.UnitFrame
local Media, Skin = engine.Media, engine.Skin
local isSecret = engine.IsSecret

-- Per kind: the frame size; frame, the frame art atlas and its anchor;
-- portrait, health, mana and name as { x, top, width, height } from the
-- frame's top left; level, the level circle's corner; rep, the target's
-- reputation strip. type names the bar atlases (UI-HUD-UnitFrame-<type>-...).
UnitFrame.ART = {
    player = {
        width = 232, height = 100, type = "Player",
        frame = { "UI-HUD-UnitFrame-Player-PortraitOn", "CENTER", 0, 0 },
        portrait = { 24, 19, 60, 60 },
        health = { 87, 46, 124, 15 }, mana = { 87, 61, 124, 10 },
        name = { 91, 31, 116, 12, "CENTER" },
        level = { "BOTTOMLEFT", 13, 7 },
    },
    target = {
        width = 232, height = 100, type = "Target",
        frame = { "UI-HUD-UnitFrame-Target-PortraitOn", "CENTER", 0, 0 },
        portrait = { 148, 19, 58, 58 },
        health = { 21, 44, 126, 15 }, mana = { 17, 60, 134, 10 },
        name = { 24, 30, 117, 12, "LEFT" },
        level = { "BOTTOMRIGHT", -13, 7 },
        rep = { "UI-HUD-UnitFrame-Target-PortraitOn-Type", "TOPRIGHT", -82, -26 },
    },
    tot = {
        width = 120, height = 49, type = "TargetofTarget",
        frame = { "UI-HUD-UnitFrame-TargetofTarget-PortraitOn", "CENTER", 0, 0 },
        portrait = { 5, 5, 37, 37 },
        health = { 45, 17.5, 70, 11 }, mana = { 42, 29.5, 78, 7 },
        name = { 44, 6, 68, 10, "LEFT" },
    },
    party = {
        width = 120, height = 53, type = "Party",
        frame = { "UI-HUD-UnitFrame-Party-PortraitOn", "TOPLEFT", 1, -2 },
        portrait = { 7, 6, 37, 37 },
        health = { 47, 19, 71, 10 }, mana = { 47, 31, 70, 7 },
        name = { 48, 7, 55, 12, "LEFT" },
    },
}

-- Power types to Blizzard's bar atlas element, for clients without PowerBarColor.
local POWER_ATLAS = { MANA = "Mana", RAGE = "Rage", FOCUS = "Focus", ENERGY = "Energy", RUNIC_POWER = "RunicPower" }
local NAME_COLOR = { 1, 0.82, 0 }

-- The options a frame in Blizzard's style takes over the player's own (cfg),
-- or nil for an unknown kind. Modules lay them over cfg (see AuroFrames).
function UnitFrame:ArtOptions(kind)
    local art = self.ART[kind]
    if not art then return nil end
    return {
        art = kind, width = art.width, height = art.height, powerHeight = art.mana[4], powerFilter = "all",
        showPortrait = true, fitText = false, textSize = 10, textStyle = "blizzard", auraPlacement = "below",
        highlightAggro = false, highlightTarget = false, highlightMouseover = false,
    }
end

-- True when the client knows atlas (always, when it cannot say).
local function hasAtlas(atlas)
    return Media:HasAtlas(atlas)
end
UnitFrame.HasAtlas = function(_, atlas) return hasAtlas(atlas) end

local function holder(frame)
    local art = frame.artHolder
    if art then return art end
    -- Above the bars (frame level + 1), below the text overlay (+ 3).
    art = CreateFrame("Frame", nil, frame)
    art:SetAllPoints(frame)
    art:SetFrameLevel(frame:GetFrameLevel() + 2)
    art.texture = art:CreateTexture(nil, "BORDER")
    art.rep = art:CreateTexture(nil, "ARTWORK")
    art.levelCircle = art:CreateTexture(nil, "OVERLAY")
    art.level = frame.overlay:CreateFontString(nil, "OVERLAY")
    Media:SetFixedFont(art.level, 11, "", nil, true)
    art.level:SetJustifyH("CENTER")
    frame.artHolder = art
    return art
end

local function place(region, frame, rect)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", frame, "TOPLEFT", rect[1], -rect[2])
    region:SetSize(rect[3], rect[4])
end

-- Lays a frame out in Blizzard's art (from Configure, out of combat): the
-- flat surface and bar textures give way to the atlases.
function UnitFrame:LayoutArt(frame, art)
    local state = frame.auro
    Skin:SetSurfaceShown(frame, false)
    local holderFrame = holder(frame)
    local texture = holderFrame.texture
    local atlas = art.frame
    texture:SetAtlas(atlas[1], true)
    texture:ClearAllPoints()
    texture:SetPoint(atlas[2], frame, atlas[2], atlas[3], atlas[4])
    texture:Show()
    holderFrame:Show()
    local portrait = frame.portrait
    if not portrait then
        portrait = frame:CreateTexture(nil, "ARTWORK")
        frame.portrait = portrait
    end
    place(portrait, frame, art.portrait)
    portrait:Show()
    for _, key in ipairs({ "health", "power" }) do
        local bar = frame[key]
        Media:Untrack(bar)
        Media:Untrack(bar.bg)
        bar.bg:Hide()
        place(bar, frame, key == "health" and art.health or art.mana)
        bar:Show()
    end
    local health = art.health
    state.edge, state.barLeft = 0, health[1]
    state.barRight = art.width - health[1] - health[3]
    state.healthWidth, state.healthHeight = health[3], health[4]
    state.healthRight, state.healthBottom = state.barRight, art.height - health[2] - health[4]
    state.powerShown = true
    frame.powerText:ClearAllPoints()
    frame.powerText:SetPoint("CENTER", frame.power, "CENTER", 0, 0)
    frame.powerText:SetJustifyH("CENTER")
    frame.powerText:SetShown(art.mana[4] >= 8)
    self:LayoutArtDetails(frame)
end

-- Gives a frame back the flat look Configure lays out after this.
function UnitFrame:RestoreFlat(frame)
    Skin:SetSurfaceShown(frame, true)
    for _, key in ipairs({ "health", "power" }) do
        local bar = frame[key]
        bar:SetSize(0, 0)
        Media:StyleStatusBar(bar)
        bar.bg:Show()
    end
    if frame.artHolder then
        frame.artHolder:Hide()
        frame.artHolder.level:Hide()
    end
    frame.nameText:SetJustifyH("LEFT")
    frame.valueText:SetJustifyH("RIGHT")
    frame.powerText:ClearAllPoints()
    frame.powerText:SetPoint("RIGHT", frame.power, "RIGHT", -4, 0)
    frame.powerText:SetJustifyH("RIGHT")
end

-- The name in Blizzard's name box above the bars, the value centred on health.
function UnitFrame:AnchorArtText(frame)
    local rect = frame.auro.art.name
    local name, value = frame.nameText, frame.valueText
    name:ClearAllPoints()
    name:SetPoint("TOPLEFT", frame, "TOPLEFT", rect[1], -rect[2])
    name:SetPoint("BOTTOMRIGHT", frame, "TOPLEFT", rect[1] + rect[3], -(rect[2] + rect[4]))
    name:SetJustifyH(rect[5] or "LEFT")
    value:ClearAllPoints()
    value:SetPoint("CENTER", frame.health, "CENTER", 0, 0)
    value:SetJustifyH("CENTER")
end

-- Blizzard's text colors: a gold name (grey when dead or offline), white values.
function UnitFrame:PaintArtText(frame)
    local state = frame.auro
    local name = frame.nameText
    Media:ClearBarTextColor(name)
    if (state.shade or 1) < 1 then
        name:SetTextColor(0.6, 0.6, 0.6)
    else
        name:SetTextColor(NAME_COLOR[1], NAME_COLOR[2], NAME_COLOR[3])
    end
    if not state.valueFaded then
        Media:ClearBarTextColor(frame.valueText)
        frame.valueText:SetTextColor(1, 1, 1)
    end
    Media:ClearBarTextColor(frame.powerText)
    frame.powerText:SetTextColor(1, 1, 1)
end

local function powerToken(unit)
    local ok, _, token = pcall(UnitPowerType, unit)
    if ok and not isSecret(token) and type(token) == "string" then return token end
end

-- The bar atlases: Blizzard's green health and its bar for the power type;
-- an unknown power falls back to Blizzard's plain bar in the power color.
function UnitFrame:ColorArt(frame)
    local state, unit = frame.auro, frame.unit
    local kind = state.art.type
    local health = frame.health
    health:SetStatusBarTexture("UI-HUD-UnitFrame-" .. kind .. "-PortraitOn-Bar-Health")
    health:SetStatusBarColor(1, 1, 1, 1)
    state.barColor = { 0.1, 0.8, 0.1 }
    local r, g, b = self:PowerColor(unit)
    state.powerColor = { r, g, b }
    local token = powerToken(unit)
    local info = token and type(PowerBarColor) == "table" and PowerBarColor[token]
    local element = type(info) == "table" and info.atlasElementName or (token and POWER_ATLAS[token])
    local atlas = element and "UI-HUD-UnitFrame-" .. kind .. "-PortraitOn-Bar-" .. element
    if atlas and not hasAtlas(atlas) then atlas = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-" .. element end
    local power = frame.power
    if atlas and hasAtlas(atlas) then
        power:SetStatusBarTexture(atlas)
        power:SetStatusBarColor(1, 1, 1, 1)
    else
        power:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        power:SetStatusBarColor(r, g, b, 1)
    end
end

-- Level and reputation -------------------------------------------------------------------------

local function difficultyColor(unit, level)
    if UnitIsUnit and UnitIsUnit(unit, "player") then return 1, 1, 1 end
    for _, api in ipairs({ GetCreatureDifficultyColor, GetQuestDifficultyColor }) do
        if type(api) == "function" then
            local ok, color = pcall(api, level)
            if ok and type(color) == "table" and type(color.r) == "number" then return color.r, color.g, color.b end
        end
    end
    return 1, 0.82, 0
end

local function updateLevel(frame)
    local art = frame.auro.art
    local holderFrame = frame.artHolder
    if not (art and art.level and holderFrame) then return end
    local text = holderFrame.level
    local ok, level = pcall(UnitLevel, frame.unit)
    if not ok or isSecret(level) or type(level) ~= "number" then
        text:SetText("")
        return
    end
    if level > 0 then
        text:SetText(level)
        text:SetTextColor(difficultyColor(frame.unit, level))
    else
        text:SetText("??")
        text:SetTextColor(1, 0.1, 0.1)
    end
end

local function updateRep(frame)
    local art = frame.auro.art
    local holderFrame = frame.artHolder
    if not (art and art.rep and holderFrame) then return end
    local ok, r, g, b = pcall(UnitSelectionColor, frame.unit)
    if ok and type(r) == "number" and not isSecret(r) and not isSecret(g) and not isSecret(b) then
        holderFrame.rep:SetVertexColor(r, g, b)
        holderFrame.rep:Show()
    else
        holderFrame.rep:Hide()
    end
end

-- Level circle and reputation strip, for the kinds that have them.
function UnitFrame:LayoutArtDetails(frame)
    local art, holderFrame = frame.auro.art, frame.artHolder
    local circle, text, rep = holderFrame.levelCircle, holderFrame.level, holderFrame.rep
    if art.level then
        local corner = art.level
        circle:SetAtlas("UI-HUD-UnitFrame-SmallCircle", true)
        circle:ClearAllPoints()
        circle:SetPoint(corner[1], frame, corner[1], corner[2], corner[3])
        circle:Show()
        text:ClearAllPoints()
        text:SetPoint("CENTER", circle, "CENTER", 0, -0.5)
        text:Show()
    else
        circle:Hide()
        text:Hide()
    end
    if art.rep then
        rep:SetAtlas(art.rep[1], true)
        rep:ClearAllPoints()
        rep:SetPoint(art.rep[2], frame, art.rep[2], art.rep[3], art.rep[4])
    else
        rep:Hide()
    end
end

UnitFrame:AddPart({
    defaults = { art = false },
    update = function(frame)
        updateLevel(frame)
        updateRep(frame)
    end,
    clear = function(frame)
        if frame.artHolder then
            frame.artHolder.level:SetText("")
            frame.artHolder.rep:Hide()
        end
    end,
    unitEvents = {
        UNIT_LEVEL = updateLevel,
        UNIT_FACTION = updateRep,
    },
})

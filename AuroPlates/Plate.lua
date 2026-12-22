-- AuroPlates: the overlay on each nameplate (PLT-01, PLT-02, PLT-04 to
-- PLT-10). An overlay is AuroPlates' own frame on the plate's base frame,
-- found through a weak table; it keeps UIParent's scale, so its 1px border
-- stays sharp on plates Blizzard shrinks with distance, and it resizes rather
-- than scales. Built from the engine's unit-frame helpers (colors, value
-- text, raid markers, health prediction), its cast bar and its client-drawn
-- auras.
local addonName, plates = ...
local engine = AuroEngine
local UnitFrame, CastBar, Skin, Media, Pixel = engine.UnitFrame, engine.CastBar, engine.Skin, engine.Media, engine.Pixel
local Auras = engine.Auras
local isSecret, SafeNumber, SafeString = engine.IsSecret, engine.SafeNumber, engine.SafeString

plates.overlays = setmetatable({}, { __mode = "k" }) -- base plate -> overlay
plates.byUnit = {}                                   -- unit token -> overlay

local CAST_GAP = 2
local QUEST_ICON = "Interface\\GossipFrame\\AvailableQuestIcon"
local MARKER_ICONS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local SUFFIX = { elite = "+", rare = " " .. Skin:Hex("silver") .. "R|r", rareelite = "+ " .. Skin:Hex("silver") .. "R|r" }

local function call(...) return plates.Call(...) end
local function px(n, region) return Pixel:Px(n, region) end

local function exists(unit)
    if not unit then return false end
    local ok, value = pcall(UnitExists, unit)
    return ok and (isSecret(value) or value == true)
end

local warned = {}
local function warn(key, message)
    if warned[key] then return end
    warned[key] = true
    engine.Log:Warn(addonName, "plate." .. key, message)
end

-- Settings as the engine's unit-frame helpers read them (frame.auro.cfg):
-- always the live profile.
local cfg = setmetatable({}, { __index = function(_, key) return plates.db and plates.db[key] end })

-- Building ----------------------------------------------------------------------------------------

local function text(parent)
    local fontString = parent:CreateFontString(nil, "OVERLAY")
    fontString:SetWordWrap(false)
    return fontString
end

local function create(base)
    local frame = CreateFrame("Frame", nil, base)
    plates.handle:SetAppearanceOwner(frame)
    frame.faded = {}
    -- The geometry the engine's health prediction reads.
    frame.auro = { owner = addonName, warned = {}, cfg = cfg, healthWidth = 1, healthHeight = 1, healthRight = 0,
        healthBottom = 0 }
    Skin:Flat(frame, "surface", "border")
    local health = Media:CreateStatusBar(frame)
    health:SetMinMaxValues(0, 1)
    health:SetValue(1)
    health.bg = health:CreateTexture(nil, "BACKGROUND")
    health.bg:SetAllPoints(health)
    frame.health = health
    -- The execute tint covers the bar's filled part only.
    local tint = health:CreateTexture(nil, "ARTWORK", nil, 7)
    tint:SetColorTexture(1, 1, 1, 1)
    tint:Hide()
    frame.executeTint = tint

    local top = CreateFrame("Frame", nil, frame)
    top:SetAllPoints(frame)
    top:SetFrameLevel(frame:GetFrameLevel() + 4)
    frame.top = top
    frame.nameText = text(top)
    frame.valueText = text(top)
    frame.levelText = text(top)
    -- The Aurochs theme's head badge for elites, rares and bosses, beside the level.
    frame.badge = top:CreateTexture(nil, "OVERLAY")
    frame.badge:Hide()
    frame.titleText = text(top)
    frame.titleText:SetTextColor(0.8, 0.8, 0.8)
    local hover = top:CreateTexture(nil, "ARTWORK")
    hover:SetAllPoints(health)
    hover:SetColorTexture(1, 1, 1, 0.12)
    if hover.SetBlendMode then hover:SetBlendMode("ADD") end
    hover:Hide()
    frame.hover = hover
    local line = top:CreateTexture(nil, "ARTWORK")
    Skin:Texture(line, "text")
    line:Hide()
    frame.executeLine = line
    local quest = top:CreateTexture(nil, "OVERLAY")
    quest:SetTexture(QUEST_ICON)
    quest:Hide()
    frame.quest = quest
    local marker = top:CreateTexture(nil, "OVERLAY")
    marker:SetTexture(MARKER_ICONS)
    marker:Hide()
    frame.raidTarget = marker

    -- Four strips just outside the border: enemies targeting you (PLT-09).
    local outline = CreateFrame("Frame", nil, frame)
    outline:SetAllPoints(frame)
    outline.edges = {}
    for i = 1, 4 do outline.edges[i] = outline:CreateTexture(nil, "ARTWORK") end
    outline:Hide()
    frame.outline = outline
    frame:Hide()
    return frame
end

-- Fonts follow the settings version, so a full update does not restyle.
local function style(frame)
    if frame.styled == plates.version then return end
    frame.styled = plates.version
    local db = plates.db
    local size = db.nameFontSize
    UnitFrame:SetTextStyle(frame.nameText, size, db.textStyle)
    UnitFrame:SetTextStyle(frame.valueText, math.max(6, size - 1), db.textStyle)
    UnitFrame:SetTextStyle(frame.levelText, size, db.textStyle)
    UnitFrame:SetTextStyle(frame.titleText, math.max(6, size - 2), db.textStyle)
end

-- Classifying ----------------------------------------------------------------------------------

local ELITE = { elite = true, rare = true, rareelite = true }

-- Target and focus, name-only, size and opacity for the unit as it is now.
local function classify(frame)
    local db, unit = plates.db, frame.unit
    local isTarget = call(UnitIsUnit, unit, "target")
    frame.isTarget = isTarget == true
    frame.isFocus = db.focusHighlight and call(UnitIsUnit, unit, "focus") == true
    local attackable = call(UnitCanAttack, "player", unit) == true
    local friendly = call(UnitIsFriend, "player", unit) == true
    local player = call(UnitIsPlayer, unit) == true
    frame.attackable = attackable
    -- Idle enemies: NPCs you can attack, out of combat and not your target. A
    -- hidden combat state keeps the bar.
    frame.idle = db.idleEnemyNameOnly and attackable and not player and not frame.isTarget
        and call(UnitAffectingCombat, unit) == false
    frame.nameOnly = (friendly and db.friendlyNameOnly) or frame.idle or false
    local size = 1
    if attackable then size = size * db.enemyScale elseif friendly then size = size * db.friendlyScale end
    local classification = call(UnitClassification, unit)
    if classification == "worldboss" then
        size = size * db.bossScale
    elseif ELITE[classification] then
        size = size * db.eliteScale
    end
    if not player and call(UnitPlayerControlled, unit) == true then size = size * db.petScale end
    -- A mob given its own size (Units.lua).
    local entry = plates:UnitEntry(unit)
    frame.unitEntry = entry
    if entry and entry.scale then size = size * entry.scale end
    if frame.isTarget and db.showTarget then size = size * db.targetScale end
    frame.size = math.min(2, math.max(0.5, size))
    -- Other plates fade only while you have a target they are known not to be.
    local faded = isTarget == false and db.nonTargetAlpha < 1 and call(UnitExists, "target") == true
    frame.baseAlpha = faded and db.nonTargetAlpha or 1
end

-- Layout ----------------------------------------------------------------------------------------------

local function pinScale(frame)
    if frame.SetIgnoreParentScale then frame:SetIgnoreParentScale(true) end
    local scale = SafeNumber(UIParent and UIParent:GetEffectiveScale(), 1)
    if scale > 0 and SafeNumber(frame:GetScale(), 1) ~= scale then frame:SetScale(scale) end
end
plates.PinScale = pinScale

local function placeOutline(frame)
    local s = px(2, frame)
    local top, bottom, left, right = frame.outline.edges[1], frame.outline.edges[2], frame.outline.edges[3],
        frame.outline.edges[4]
    for _, edge in ipairs(frame.outline.edges) do edge:ClearAllPoints() end
    top:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", -s, 0)
    top:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", s, 0)
    top:SetHeight(s)
    bottom:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -s, 0)
    bottom:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", s, 0)
    bottom:SetHeight(s)
    left:SetPoint("TOPRIGHT", frame, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", 0, 0)
    left:SetWidth(s)
    right:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, 0)
    right:SetWidth(s)
end

-- The target's mark: a white border in Flat; in the Aurochs theme the iron
-- rim turns gold instead (a white line on iron read as a pale smear).
local function targetMarked(frame)
    return frame.isTarget and plates.db.showTarget
end

-- The Aurochs rim carries the plate's mark, one ring only: the threat
-- colour while the unit targets you, gold for your target, else iron.
-- Returns whether the rim shows (then the separate threat outline stays off).
local function paintRim(frame)
    local Theme = engine.Theme
    local edge = Theme:GetEdge(frame)
    if not (edge and edge:IsShown()) then return false end
    if frame.threatened then
        local c = plates:Color("targetingMe")
        Theme:SetEdgeColor(frame, c[1], c[2], c[3])
    elseif targetMarked(frame) then
        Theme:SetEdgeColor(frame, Skin:RGB("caution"))
    else
        Theme:SetEdgeColor(frame)
    end
    return true
end

local function borderRole(frame)
    if targetMarked(frame) and not engine.Theme:EdgesOn() then return "text" end
    if frame.isFocus then return "accent" end
    return "border"
end

-- Size, the health bar's inset, the border and everything placed by them.
local function layout(frame)
    local db = plates.db
    pinScale(frame)
    local Theme = engine.Theme
    local aurochs = Theme:EdgesOn()
    local width = (db.width + (aurochs and Theme.PLATE_EXTRA_WIDTH or 0)) * frame.size
    local height = (db.height + (aurochs and Theme.PLATE_EXTRA_HEIGHT or 0)) * frame.size
    if frame.width ~= width or frame.height ~= height then
        frame.width, frame.height = width, height
        frame:SetSize(width, height)
    end
    local inset = px(1, frame)
    local state = frame.auro
    state.healthWidth, state.healthHeight = math.max(1, width - 2 * inset), math.max(1, height - 2 * inset)
    state.healthRight, state.healthBottom, state.appliedLoss = inset, inset, nil
    local health = frame.health
    health:ClearAllPoints()
    health:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
    health:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
    Skin:Flat(frame, "surface", borderRole(frame))
    Theme:SetEdge(frame, aurochs and not frame.nameOnly, Theme.PLATE_EDGE_WIDTH)
    paintRim(frame)
    UnitFrame:ConfigurePrediction(frame)
    local fill = health.GetStatusBarTexture and health:GetStatusBarTexture()
    frame.executeTint:ClearAllPoints()
    if fill then frame.executeTint:SetAllPoints(fill) else frame.executeTint:SetAllPoints(health) end
    frame.executeLine:SetWidth(px(1, frame))
    placeOutline(frame)
    local cast = frame.cast
    if cast and CastBar:IsEnabled(cast) then
        -- In Aurochs the cast bar wears the same fine rim, both rims clear.
        Theme:SetEdge(cast, aurochs, Theme.PLATE_EDGE_WIDTH)
        local gap = px(CAST_GAP, frame) + Theme:EdgeRoom(frame) + Theme:EdgeRoom(cast)
        cast:ClearAllPoints()
        cast:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -gap)
        cast:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, -gap)
    end
end

-- Name, level, title, marker and quest icon for a full or name-only plate.
local function arrange(frame)
    local nameOnly, name = frame.nameOnly, frame.nameText
    Skin:SetSurfaceShown(frame, not nameOnly)
    frame.health:SetShown(not nameOnly)
    frame.valueText:SetShown(not nameOnly and plates.db.healthFormat ~= "none")
    if nameOnly then frame.hover:Hide() end
    name:ClearAllPoints()
    -- Text clears the Aurochs rim.
    local gap = px(1, frame) + engine.Theme:EdgeRoom(frame)
    local level, badge = frame.levelText, frame.badge
    level:ClearAllPoints()
    badge:ClearAllPoints()
    local levelShown, badgeShown = frame.levelShown, frame.badgeShown and not nameOnly
    level:SetShown(levelShown)
    badge:SetShown(badgeShown)
    if nameOnly then
        name:SetJustifyH("CENTER")
        name:SetPoint("CENTER", frame, "CENTER", 0, 0)
    elseif not engine.Theme:EdgesOn() then
        -- Flat, as Blizzard's: the full name centred above the bar, free to
        -- pass its ends, the level after it.
        name:SetJustifyH("CENTER")
        name:SetPoint("BOTTOM", frame, "TOP", 0, gap)
        level:SetPoint("BOTTOMLEFT", name, "BOTTOMRIGHT", px(3, frame), 0)
    else
        -- Aurochs: one row above the bar, as most nameplate addons lay it out: the
        -- name from the bar's left end, cut short before the level; the
        -- level and the Aurochs head (in place of + and R) at the right end.
        local reserve = 0
        if badgeShown then
            local size = Pixel:Snap(math.min(engine.Theme.PLATE_HEAD_SIZE, (plates.db.nameFontSize + 4) * frame.size),
                frame)
            badge:SetSize(size, size)
            badge:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, gap - px(2, frame))
            reserve = size + px(2, frame)
        end
        if levelShown then
            level:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -reserve, gap)
            reserve = reserve + SafeNumber(level:GetStringWidth(), 0) + px(4, frame)
        end
        name:SetJustifyH("LEFT")
        name:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, gap)
        name:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -reserve, gap)
    end
    -- Health text: centred in Flat; at the bar's right end in Aurochs, under
    -- the level, as the row above is laid out.
    frame.valueText:ClearAllPoints()
    if engine.Theme:EdgesOn() then
        frame.valueText:SetPoint("RIGHT", frame.health, "RIGHT", -px(2, frame), 0)
    else
        frame.valueText:SetPoint("CENTER", frame.health, "CENTER", 0, 0)
    end
    frame.titleText:ClearAllPoints()
    frame.titleText:SetPoint("TOP", name, "BOTTOM", 0, -gap)
    frame.titleText:SetShown(nameOnly and frame.title ~= nil)
    -- Raid markers stay on name-only plates (groups find marked players by
    -- them), above the name there.
    local marker = frame.raidTarget
    marker:ClearAllPoints()
    if nameOnly then
        marker:SetSize(14, 14)
        marker:SetPoint("BOTTOM", name, "TOP", 0, px(2, frame))
    else
        local size = math.min(20, frame.height + 6)
        marker:SetSize(size, size)
        marker:SetPoint("RIGHT", frame, "LEFT", -px(3, frame), 0)
    end
    frame.quest:ClearAllPoints()
    frame.quest:SetSize(12, 12)
    frame.quest:SetPoint("LEFT", frame, "RIGHT", px(3, frame), 0)
end

-- Parts -------------------------------------------------------------------------------------------------

local function updateName(frame)
    local unit, name = frame.unit, frame.nameText
    local ok, value = pcall(UnitFrame.DisplayName, UnitFrame, unit)
    if not (ok and pcall(name.SetText, name, value)) then name:SetText("") end
    -- Idle enemies show only a name, so it carries their reaction whatever the setting.
    local colored = plates.db.nameColor == "unit" or frame.idle
    if colored and call(UnitIsDeadOrGhost, unit) ~= true and call(UnitIsConnected, unit) ~= false then
        name:SetTextColor(plates:NameColor(unit))
    else
        name:SetTextColor(1, 1, 1)
    end
end

local function updateLevel(frame)
    local db, unit = plates.db, frame.unit
    local label, r, g, b, badge = "", 1, 1, 1, nil
    if db.showLevelBadge then
        local level = call(type(UnitEffectiveLevel) == "function" and UnitEffectiveLevel or UnitLevel, unit)
        local classification = call(UnitClassification, unit)
        if type(level) ~= "number" then level = nil end
        local boss = classification == "worldboss" or (level and level < 0)
        -- The Aurochs theme draws a head badge in place of + and R. Blizzard's
        -- PvP classification art wins over both.
        if not frame.pvpClassification then badge = engine.Theme:PlateHead(boss and "boss" or classification) end
        if boss then
            label, r, g, b = "??", 1, 0.2, 0.2
        elseif level and level > 0 then
            label = tostring(level) .. ((frame.pvpClassification or badge) and "" or SUFFIX[classification] or "")
            if frame.attackable then
                local color = call(GetCreatureDifficultyColor, level) or call(GetQuestDifficultyColor, level)
                if type(color) == "table" then
                    local cr, cg, cb = SafeNumber(color.r), SafeNumber(color.g), SafeNumber(color.b)
                    if cr and cg and cb then r, g, b = cr, cg, cb end
                end
            end
        end
    end
    frame.levelText:SetText(label)
    frame.levelText:SetTextColor(r, g, b)
    if badge then frame.badge:SetTexture(badge, nil, nil, "TRILINEAR") end
    frame.badgeShown = badge ~= nil
    -- Blizzard's level difference icon stays while the overlay shows no level.
    frame.levelShown = label ~= "" and not frame.nameOnly
end

-- NPC titles ("<Innkeeper>") from the unit's tooltip, under name-only names.
-- Cached by GUID; a hidden GUID is looked up each time. No readable line, no title.
local titles, titleCount = {}, 0
function plates:NpcTitle(unit)
    if not (C_TooltipInfo and type(C_TooltipInfo.GetUnit) == "function") then return nil end
    local guid = call(UnitGUID, unit)
    guid = type(guid) == "string" and guid or nil
    if guid and titles[guid] ~= nil then return titles[guid] or nil end
    local ok, data = pcall(C_TooltipInfo.GetUnit, unit)
    local title
    if ok and type(data) == "table" and not isSecret(data) and type(data.lines) == "table" then
        for i = 2, 3 do
            local entry = data.lines[i]
            local line = type(entry) == "table" and SafeString(entry.leftText, nil)
            if line and line:match("^<.+>$") then title = line; break end
        end
    end
    if guid and ok then
        if titleCount >= 500 then titles, titleCount = {}, 0 end
        titles[guid], titleCount = title or false, titleCount + 1
    end
    return title
end

local function updateTitle(frame)
    local db = plates.db
    local title
    if frame.nameOnly and db.showNpcTitle and call(UnitIsPlayer, frame.unit) ~= true then
        title = plates:NpcTitle(frame.unit)
    end
    frame.title = title
    frame.titleText:SetText(title or "")
end

-- Execute range tints the bar: readable health shows or hides it; hidden
-- health uses a step curve the client evaluates (full alpha at or below the
-- threshold, none above). Curves are kept by threshold and color.
local curves = {}
local function executeCurve(percent, c)
    if type(CreateColor) ~= "function" or type(UnitHealthPercent) ~= "function"
        or not (C_CurveUtil and type(C_CurveUtil.CreateColorCurve) == "function") then return nil end
    local key = string.format("%d:%.3f:%.3f:%.3f", percent, c[1], c[2], c[3])
    if curves[key] ~= nil then return curves[key] or nil end
    local ok, curve = pcall(function()
        local made, edge = C_CurveUtil.CreateColorCurve(), percent / 100
        made:AddPoint(0, CreateColor(c[1], c[2], c[3], 1))
        made:AddPoint(edge, CreateColor(c[1], c[2], c[3], 1))
        made:AddPoint(math.min(1, edge + 0.001), CreateColor(c[1], c[2], c[3], 0))
        made:AddPoint(1, CreateColor(c[1], c[2], c[3], 0))
        return made
    end)
    curves[key] = ok and curve or false
    return ok and curve or nil
end

local function updateExecute(frame)
    local db, unit = plates.db, frame.unit
    local percent = db.executePercent
    local enemy = not frame.nameOnly and percent > 0 and frame.attackable
    local line = frame.executeLine
    if enemy then
        local offset = frame.auro.healthWidth * percent / 100
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", frame.health, "TOPLEFT", offset, 0)
        line:SetPoint("BOTTOMLEFT", frame.health, "BOTTOMLEFT", offset, 0)
    end
    line:SetShown(enemy)
    local tint = frame.executeTint
    if not (enemy and db.executeColor) then tint:Hide(); return end
    local c = plates:Color("execute")
    local readable = plates:HealthPercent(unit)
    if readable then
        tint:SetVertexColor(c[1], c[2], c[3], 1)
        tint:SetShown(readable * 100 <= percent)
        return
    end
    local curve = executeCurve(percent, c)
    local drawn = false
    if curve then
        local ok, r, g, b, a = UnitFrame:CurveColor(unit, curve)
        drawn = ok and pcall(tint.SetVertexColor, tint, r, g, b, a)
    end
    tint:SetShown(drawn)
end

local function updateColor(frame)
    local unit, health = frame.unit, frame.health
    local r, g, b, state, tanking = plates:BarColor(unit)
    -- A mob given its own color keeps it, except when tapped by others.
    local entry = frame.unitEntry
    if entry and entry.color and state ~= "tapped" and state ~= "class" then
        r, g, b, state = entry.color[1], entry.color[2], entry.color[3], "unit"
    end
    health:SetStatusBarColor(r, g, b, 1)
    Media:SetBarBackground(health.bg, r * 0.22, g * 0.22, b * 0.22, 1)
    if state == "gradientHidden" then
        UnitFrame:PaintHealthGradient(health, health.bg, unit)
    elseif state == "threatHidden" then
        -- The client picks the tanking or reaction color from the hidden flag.
        local fill = health:GetStatusBarTexture()
        local yes, no = plates:HiddenThreatColors(unit)
        local drawn = yes and fill and type(fill.SetVertexColorFromBoolean) == "function"
            and pcall(fill.SetVertexColorFromBoolean, fill, tanking, yes, no)
        if not drawn then
            state = "reaction"
            warn("threatHidden", "Nameplate threat is hidden and this client cannot draw it; using reaction colors.")
        end
    end
    frame.colorState = state
    if not frame.valueFaded then Media:SetBarTextColor(frame.valueText, r, g, b, 1, 1, 1) end
    -- The outline sits outside the border, never competing with target or focus
    -- (Flat; in Aurochs the rim takes the threat colour instead).
    local outline = frame.outline
    local show = not frame.nameOnly and plates:TargetingMe(unit)
    frame.threatened = show and true or false
    if paintRim(frame) then show = false end
    if show then
        local c = plates:Color("targetingMe")
        for _, edge in ipairs(outline.edges) do edge:SetColorTexture(c[1], c[2], c[3], 0.9) end
    end
    outline:SetShown(show)
end

local function updateHealth(frame, colored)
    local unit, health = frame.unit, frame.health
    local ok = pcall(function()
        health:SetMinMaxValues(0, UnitHealthMax(unit))
        health:SetValue(UnitHealth(unit))
    end)
    if not ok then warn("health", "Nameplate health could not be shown.") end
    local db = plates.db
    frame.valueFaded = nil
    if db.healthFormat ~= "none" and not frame.nameOnly then
        local result = UnitFrame:SetValueText(frame.valueText, unit, false, db.healthFormat, db.numberStyle,
            db.healthCustom)
        frame.valueFaded = result == "faded" or nil
    end
    if db.healthGradient and not colored then updateColor(frame) end
    updateExecute(frame)
    if not frame.nameOnly then UnitFrame:UpdatePrediction(frame) end
end

function plates:UpdateQuest(frame)
    local unit, shown = frame.unit, false
    if self.db.showQuestMarker and not frame.nameOnly then
        shown = call(UnitIsQuestBoss, unit) == true
        if not shown and C_QuestLog then shown = call(C_QuestLog.UnitIsRelatedToActiveQuest, unit) == true end
    end
    frame.quest:SetShown(shown)
end

-- Cast bar (PLT-06): the engine's under the plate, or Blizzard's ------------------------------------------

local function configureCast(frame)
    local db = plates.db
    local wanted = frame.active and db.showCast and db.castStyle == "auro" and CastBar:IsSupported()
    if not wanted then
        if frame.cast then CastBar:SetEnabled(frame.cast, false) end
        return
    end
    if frame.cast then CastBar:SetUnit(frame.cast, frame.unit) else frame.cast = CastBar:Create(addonName, frame, frame.unit) end
    CastBar:Configure(frame.cast, { height = db.castHeight, showIcon = true, showTime = true,
        showTarget = db.castTarget, textStyle = db.textStyle })
    CastBar:SetEnabled(frame.cast, true)
    local cast = frame.cast
    cast:ClearAllPoints()
    cast:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -px(CAST_GAP, frame))
    cast:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, -px(CAST_GAP, frame))
end

-- Auras (PLT-07): Blizzard's, or AuroUI's row above the name ----------------------------------------------
-- The client finds, sorts and times the auras in its AuraContainer (the
-- engine's Auras), in combat too; AuroPlates reads no aura data. The
-- priority highlight is the client's own filters: debuffs your group can
-- dispel and enemy buffs you can purge or steal come first, in the accent
-- border. A container cannot be destroyed or lose groups, so each overlay
-- keeps one per set of groups and hides the others.

local AURA_GAP = 1
local DEBUFFS = "HARMFUL|INCLUDE_NAME_PLATE_ONLY"
local DISPELLABLE = "HARMFUL|RAID|INCLUDE_NAME_PLATE_ONLY"
local STEALABLE = "HELPFUL|RAID_PLAYER_DISPELLABLE"

local function whole(value) return math.floor(SafeNumber(value, 0) + 0.5) end

-- The row's groups: { key, filter, count, border }, border "accent",
-- "dispel" (the debuff type) or nil (the skin's). plain: without the "!RAID"
-- negation, for a client that refuses it.
local function auraGroups(plain)
    local db = plates.db
    local debuffs, buffs = whole(db.auraDebuffs), whole(db.auraBuffs)
    local mine = db.auraOnlyMine and DEBUFFS .. "|PLAYER" or DEBUFFS
    local all
    if db.auraPriority then
        all = { { "dispel", DISPELLABLE, debuffs, "accent" }, { "steal", STEALABLE, buffs, "accent" },
            { "debuffs", plain and mine or mine .. "|!RAID", debuffs, "dispel" } }
    else
        all = { { "debuffs", mine, debuffs, "dispel" }, { "buffs", STEALABLE, buffs } }
    end
    local groups = {}
    for _, group in ipairs(all) do
        if group[3] > 0 then groups[#groups + 1] = group end
    end
    return groups
end

local function auraSignature(groups)
    local parts = {}
    for _, group in ipairs(groups) do
        parts[#parts + 1] = group[1] .. "=" .. group[2] .. "/" .. string.format("%d", group[3])
    end
    return table.concat(parts, ":")
end

-- Painted once, as the client creates each button (Auras' rule).
local function auraInitializer(frame, border)
    return function(button)
        frame.auraButtons[#frame.auraButtons + 1] = button
        local color
        if border == "accent" then
            local accent = Skin:GetColors(addonName).accent
            color = { accent[1], accent[2], accent[3], accent[4] or 1 }
        elseif border == "dispel" then
            color = Auras.UNTYPED
        end
        Auras:StyleButton(button, { owner = addonName, border = color, dispel = border == "dispel",
            size = whole(plates.db.auraSize), showTime = false, showStacks = true, sweep = true,
            -- Your own debuffs light up in their refresh window.
            refresh = border == "dispel" and plates.db.auraOnlyMine and true or false })
    end
end

-- One container with groups, or false. quiet: a refusal is not reported.
local function buildAuras(frame, groups, quiet)
    local container = Auras:CreateContainer(addonName, frame.auraRow, nil)
    if not container then return false end
    local keys = {}
    local function add()
        for _, group in ipairs(groups) do
            container:AddAuraGroup(group[1], group[2],
                { maxFrameCount = group[3], initializeFrame = auraInitializer(frame, group[4]) })
            keys[#keys + 1] = group[1]
        end
    end
    local ok
    if quiet then
        ok = pcall(add)
    else
        ok = Auras:Try(addonName, "row", "the nameplate aura row could not be set up; Blizzard's auras stay", add)
    end
    if not ok then
        container:Hide()
        return false
    end
    container.auroGroups = keys
    return container
end

-- The row's place above the name and the container's flow; again only when
-- the plate's width changes (target size).
local function placeAuras(frame)
    local container, row = frame.auraSet, frame.auraRow
    if not container then
        if row then row:Hide() end
        return
    end
    local size, width = whole(plates.db.auraSize), frame.width or plates.db.width
    if frame.auraPlaced ~= width .. ":" .. size then
        frame.auraPlaced = width .. ":" .. size
        row:ClearAllPoints()
        row:SetPoint("BOTTOM", frame.nameText, "TOP", 0, px(2, frame))
        row:SetSize(width, size)
        Auras:Try(addonName, "rowLayout", "the nameplate aura row could not be laid out", function()
            container:ClearAllPoints()
            container:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
            container:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
            local flow = AnchorUtil.FlowDirection
            container:SetFlowLayoutGrowthDirection(flow.Right, flow.Up or flow.Down)
            container:SetFlowLayoutMaximumLineSize(width)
            local spacing = px(AURA_GAP, frame)
            local layout = { elementSpacing = spacing, lineSpacing = spacing, elementWidth = size, elementHeight = size }
            for _, key in ipairs(container.auroGroups) do container:SetAuraGroupLayout(key, layout) end
        end)
    end
    row:SetShown(not frame.nameOnly)
end

local function hideAuras(frame)
    local container = frame.auraSet
    if container then
        container:Hide()
        if pcall(container.SetUnit, container, nil) then container.auroUnit = nil end
    end
    frame.auraSet, frame.auraPlaced = nil, nil
    if frame.auraRow then frame.auraRow:Hide() end
end

-- Builds or picks the row's container for the settings, or hides the row
-- (Blizzard's auras then stay; Native.lua fades them only while it shows).
local function configureAuras(frame)
    local db = plates.db
    if not (frame.active and db.auraStyle == "auro" and Auras:ContainersSupported()) then return hideAuras(frame) end
    local groups = auraGroups()
    if #groups == 0 then return hideAuras(frame) end
    if not frame.auraRow then
        local row = CreateFrame("Frame", nil, frame)
        row:SetFrameLevel(frame.top:GetFrameLevel() + 1)
        frame.auraRow, frame.auraContainers, frame.auraButtons = row, {}, {}
    end
    local key = auraSignature(groups)
    local container = frame.auraContainers[key]
    if container == nil then
        container = buildAuras(frame, groups, db.auraPriority)
        if not container and db.auraPriority then container = buildAuras(frame, auraGroups(true)) end
        frame.auraContainers[key] = container
    end
    if frame.auraSet and frame.auraSet ~= container then hideAuras(frame) end
    if not container then return end
    if frame.auraSet ~= container then frame.auraSet, frame.auraPlaced = container, nil end
    if container.auroUnit ~= frame.unit and pcall(container.SetUnit, container, frame.unit) then
        container.auroUnit = frame.unit
    end
    container:Show()
    local size = whole(db.auraSize)
    for _, button in ipairs(frame.auraButtons) do Auras:SizeButton(button, size, false, true) end
    frame.auraPlaced = nil
    placeAuras(frame)
end

-- Updates -----------------------------------------------------------------------------------------------

-- Everything, for a new unit, a changed unit or changed settings.
function plates:Update(frame)
    if not (frame.active and exists(frame.unit)) then return end
    style(frame)
    classify(frame)
    frame.pvpClassification = self:ShowsPvPClassification(frame.unitFrame)
    layout(frame)
    updateName(frame)
    updateLevel(frame)
    updateTitle(frame)
    arrange(frame)
    placeAuras(frame)
    updateColor(frame)
    updateHealth(frame, true)
    self:UpdateQuest(frame)
    UnitFrame:UpdateRaidTarget(frame)
    frame:SetAlpha(frame.baseAlpha)
    if self.mouseover == frame and frame.nameOnly then
        frame.hover:Hide()
        self.mouseover = nil
    end
    self:SyncBlizzard(frame)
end

-- One kind of update on every shown overlay: "threat", "marker", "quest" or
-- nil for everything.
function plates:UpdateAll(scope)
    for _, frame in pairs(self.byUnit) do
        if frame.active then
            if scope == "threat" then
                updateColor(frame)
            elseif scope == "marker" then
                UnitFrame:UpdateRaidTarget(frame)
            elseif scope == "quest" then
                self:UpdateQuest(frame)
            else
                self:Update(frame)
            end
        end
    end
end

local HEALTH = {
    UNIT_HEALTH = true, UNIT_MAXHEALTH = true, UNIT_ABSORB_AMOUNT_CHANGED = true, UNIT_HEAL_PREDICTION = true,
    UNIT_HEAL_ABSORB_AMOUNT_CHANGED = true, UNIT_MAX_HEALTH_MODIFIERS_CHANGED = true,
}
local THREAT = { UNIT_THREAT_LIST_UPDATE = true, UNIT_THREAT_SITUATION_UPDATE = true, UNIT_TARGET = true }
plates.UNIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_PREDICTION",
    "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "UNIT_MAX_HEALTH_MODIFIERS_CHANGED", "UNIT_THREAT_LIST_UPDATE",
    "UNIT_THREAT_SITUATION_UPDATE", "UNIT_TARGET", "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_FLAGS",
    "UNIT_CONNECTION", "UNIT_LEVEL", "UNIT_CLASSIFICATION_CHANGED", "UNIT_AURA" }

-- A unit event for any unit: only nameplate units with an overlay take it.
function plates:OnUnitEvent(event, unit)
    local frame = type(unit) == "string" and self.byUnit[unit]
    if not (frame and frame.active) then return end
    if HEALTH[event] then
        updateHealth(frame)
    elseif THREAT[event] then
        updateColor(frame)
    elseif event == "UNIT_AURA" then
        -- Honor rank art can come and go with auras; only that is checked here.
        if self:ShowsPvPClassification(frame.unitFrame) ~= frame.pvpClassification then self:Update(frame) end
    else
        self:Update(frame)
    end
end

-- Target and focus change size, borders, opacity and idle name-only plates;
-- targeting decides whether a soft-interact plate is AuroPlates'.
function plates:UpdateTargets()
    local changed = {}
    for unit, frame in pairs(self.byUnit) do
        if frame.unitFrame and (frame.active == true) == self:KeepsBlizzard(unit) then changed[#changed + 1] = unit end
    end
    for _, unit in ipairs(changed) do self:Attach(unit) end
    self:UpdateAll()
    self:UpdateMouseover()
end

-- The plate under the cursor brightens. No event tells when the cursor
-- leaves a unit, so a ticker polls while a highlight shows.
function plates:UpdateMouseover()
    local found
    if self.active and self.db.mouseoverHighlight and call(UnitExists, "mouseover") == true then
        for unit, frame in pairs(self.byUnit) do
            if frame.active and not frame.nameOnly and call(UnitIsUnit, unit, "mouseover") == true then
                found = frame
                break
            end
        end
    end
    local previous = self.mouseover
    if previous ~= found then
        if previous then previous.hover:Hide() end
        if found then found.hover:Show() end
        self.mouseover = found
    end
    if found then
        self.handle:Ticker("mouseover", 0.1, function() return self:UpdateMouseover() ~= nil end)
    end
    return found
end

-- Attaching -------------------------------------------------------------------------------------------

-- Gives back Blizzard's plate for unit and puts the overlay away.
function plates:Detach(unit)
    local frame = self.byUnit[unit]
    if not frame then return end
    self.byUnit[unit] = nil
    frame.active = false
    self:RestoreBlizzard(frame)
    if frame.cast then CastBar:SetEnabled(frame.cast, false) end
    hideAuras(frame)
    UnitFrame:ClearPrediction(frame)
    frame.hover:Hide()
    if self.mouseover == frame then self.mouseover = nil end
    frame.unit, frame.unitFrame = nil, nil
    frame:Hide()
end

-- Puts an overlay on unit's plate, unless the plate stays Blizzard's.
-- retry: the one retry for a plate that had no unit frame yet.
function plates:Attach(unit, retry)
    self:Detach(unit)
    if not self.active then return end
    local base, unitFrame = self:FindPlate(unit)
    if not base then return end
    local frame = self.overlays[base]
    if not frame then
        frame = create(base)
        self.overlays[base] = frame
    end
    -- One base serves one unit, and one unit frame one overlay: Blizzard may
    -- hand either on before the old unit's removal arrives.
    if frame.unit and frame.unit ~= unit then self:Detach(frame.unit) end
    if unitFrame then
        for other, holder in pairs(self.byUnit) do
            if holder.unitFrame == unitFrame then self:Detach(other); break end
        end
    end
    frame.unit, frame.unitFrame = unit, unitFrame
    self.byUnit[unit] = frame
    if not unitFrame then
        -- Blizzard may give the plate its unit frame after this event: try
        -- once more on the next frame.
        frame.active = false
        frame:Hide()
        if not retry then
            self.handle:After(0, function()
                if self.active and self.byUnit[unit] == frame and not frame.unitFrame then self:Attach(unit, true) end
            end)
        end
        return
    end
    if self:KeepsBlizzard(unit) then
        frame.active = false
        frame:Hide()
        return
    end
    frame.active = true
    frame:ClearAllPoints()
    local anchor = unitFrame.HealthBarsContainer
    if type(anchor) ~= "table" or plates.Forbidden(anchor) then anchor = base end
    frame:SetPoint("CENTER", anchor, "CENTER", 0, 0)
    frame:Show()
    configureCast(frame)
    configureAuras(frame)
    self:Update(frame)
end

local function visibleUnits()
    local units = {}
    if not (C_NamePlate and type(C_NamePlate.GetNamePlates) == "function") then return units end
    local ok, list = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(list) ~= "table" then return units end
    for _, base in ipairs(list) do
        local token = type(base) == "table" and not plates.Forbidden(base) and base.namePlateUnitToken
        if type(token) == "string" and not isSecret(token) then units[#units + 1] = token end
    end
    return units
end

-- Plates on screen that never reached AuroPlates (the self-test).
function plates:CountMissing()
    local missing = 0
    for _, unit in ipairs(visibleUnits()) do
        if not self.byUnit[unit] and self:FindPlate(unit) then missing = missing + 1 end
    end
    return missing
end

-- Every plate again (turning on, a loading screen, soft-interact changes).
-- Returns how many plates AuroPlates draws.
function plates:RefreshAll()
    local units = {}
    for unit in pairs(self.byUnit) do units[#units + 1] = unit end
    for _, unit in ipairs(units) do self:Detach(unit) end
    if not self.active then return 0 end
    local count = 0
    for _, unit in ipairs(visibleUnits()) do
        self:Attach(unit)
        local frame = self.byUnit[unit]
        if frame and frame.active then count = count + 1 end
    end
    self:UpdateMouseover()
    return count
end

-- Changed settings: fonts, cast bars, layout and colors on every overlay.
function plates:Restyle()
    self.version = (self.version or 0) + 1
    for _, frame in pairs(self.byUnit) do
        configureCast(frame)
        configureAuras(frame)
        self:Update(frame)
    end
    self:UpdateMouseover()
end

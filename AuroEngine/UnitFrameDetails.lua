-- Unit frame details (M5b), parts of the engine builder (UnitFrame.lua):
--   * the 2D portrait and its combat feedback (damage and healing numbers);
--   * the level badge on the portrait's bottom outer corner, with a short
--     elite or rare mark (ElvUI's);
--   * the detail row under the frame: level (when there is no portrait),
--     leader, raid group, quest boss, PvP (with the player's timer), threat
--     and role;
--   * status icons: combat, resting, role, a state icon (ready check,
--     summon, resurrection, other phase) and pet happiness, on the portrait's
--     bottom inner corner opposite the level, or on the top edge without one;
--   * highlights: an aggro border and a mouseover wash.
-- A restricted value leaves its item out quietly, as Blizzard's frames do.
local _, engine = ...
local UnitFrame = engine.UnitFrame
local isSecret, SafeNumber = engine.IsSecret, engine.SafeNumber
local ICONS = engine.Media.ICON_PATH

local function option(frame, key) return UnitFrame:Option(frame, key) end

-- A readable value from api(...), or nil (missing, failed or restricted).
local function read(api, ...)
    if type(api) ~= "function" then return nil end
    local ok, value = pcall(api, ...)
    if ok and not isSecret(value) then return value end
end

-- Portrait --------------------------------------------------------------------------------

UnitFrame.PORTRAIT_CROP = 0.15

-- Blizzard's portraits are round; the square inside the circle shows no edge.
function UnitFrame:UpdatePortrait(frame)
    local portrait = frame.portrait
    if engine.Theme then
        engine.Theme:UpdateBorder(frame)
        local edged = engine.Theme:UpdateEdge(frame)
        -- Horns come and go with the unit: what hangs below follows the rim.
        local state = frame.auro
        if state and edged ~= state.edged then
            state.edged = edged
            self:PlaceBelow(frame)
        end
        self:PlaceLevelBadge(frame)
    end
    if not portrait or not option(frame, "showPortrait") then return end
    local ok, result = pcall(SetPortraitTexture, portrait, frame.unit)
    if not ok or result == false then
        portrait:SetTexture(nil)
        self:Warn(frame, "portrait", "The portrait cannot be drawn")
        return
    end
    self:Recovered(frame, "portrait")
    local crop = self.PORTRAIT_CROP
    portrait:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
end

local function fade(holder, elapsed)
    holder.remaining = holder.remaining - elapsed
    if holder.remaining <= 0 then
        holder:SetScript("OnUpdate", nil)
        holder:Hide()
    else
        holder:SetAlpha(math.min(1, holder.remaining * 2))
    end
end

local FEEDBACK = { MISS = true, DODGE = true, PARRY = true, BLOCK = true, RESIST = true, ABSORB = true, IMMUNE = true }

-- Damage and healing on the portrait for a moment, as Blizzard's frames.
function UnitFrame:CombatFeedback(frame, action, amount)
    local holder = frame.feedback
    if not holder or not option(frame, "showCombatFeedback") or not frame.portrait or not frame.portrait:IsShown() then
        return
    end
    if isSecret(action) then return end
    local text = holder.text
    if action == "HEAL" or action == "WOUND" then UnitFrame:StyleText(frame, text, holder.numberSize or 16) end
    if action == "HEAL" then
        text:SetTextColor(0.3, 1, 0.4)
        if not pcall(text.SetFormattedText, text, "+%d", amount) then return end
    elseif action == "WOUND" then
        text:SetTextColor(1, 0.3, 0.25)
        if not pcall(text.SetFormattedText, text, "-%d", amount) then return end
    elseif FEEDBACK[action] then
        -- Words (Dodge, Parry) a size smaller than numbers, so they fit the portrait.
        UnitFrame:StyleText(frame, text, holder.wordSize or 12)
        text:SetTextColor(1, 1, 1)
        text:SetText(action:sub(1, 1) .. action:sub(2):lower())
    else
        return
    end
    holder.remaining = 1.2
    holder:SetAlpha(1)
    holder:Show()
    holder:SetScript("OnUpdate", fade)
end

-- The detail row ------------------------------------------------------------------------------

local CLASSIFICATIONS = { elite = "Elite", rare = "Rare", rareelite = "Rare elite", worldboss = "Boss" }
local SHORT_CLASSIFICATIONS = { elite = "+", rare = "R", rareelite = "R+", worldboss = "B" }
local THREAT_LABELS = { [1] = "High threat", [2] = "Losing aggro", [3] = "Aggro" }
local ROLES = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }

local function hex(r, g, b)
    return string.format("%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- Level colored by difficulty, as Blizzard's target frame; "Boss" for ??.
-- short: the badge's form, "??" and a one or two letter mark. horned: the
-- frame wears the Aurochs theme's horns, whose metal already says elite,
-- rare or boss (as Blizzard's dragon), so no mark or badge.
local function horned(frame) return engine.Theme ~= nil and engine.Theme:HasHorns(frame) end

local function levelLabel(unit, short, horned)
    local level = read(UnitEffectiveLevel or UnitLevel, unit)
    if type(level) ~= "number" then return end
    local label = level < 0 and (short and "??" or "Boss") or tostring(level)
    local colorOf = GetCreatureDifficultyColor or GetQuestDifficultyColor
    local player = read(UnitIsPlayer, unit)
    if level > 0 and type(colorOf) == "function" and not (UnitIsUnit and read(UnitIsUnit, unit, "player")) then
        local ok, color = pcall(colorOf, level)
        if ok and type(color) == "table" and type(color.r) == "number" then
            label = "|cff" .. hex(color.r, color.g, color.b) .. label .. "|r"
        end
    end
    if horned then return label end
    local classification = not player and read(UnitClassification, unit)
    -- The Aurochs theme's head badge, drawn in the text, in place of the mark.
    local badge = not player and engine.Theme
        and engine.Theme:Badge(level < 0 and "boss" or (type(classification) == "string" and classification or nil))
    if badge then return label .. " |T" .. badge .. ":0|t" end
    local names = short and SHORT_CLASSIFICATIONS or CLASSIFICATIONS
    if classification and names[classification] and not (level < 0 and classification == "worldboss") then
        label = label .. (short and "" or " ") .. names[classification]
    end
    return label
end

-- The level goes on the portrait while one is shown, else in the detail row.
local function levelOnPortrait(frame)
    return option(frame, "showLevel") and option(frame, "showPortrait") and frame.portrait and true or false
end

-- The unit's raid group number, or nil outside a raid.
function UnitFrame:RaidGroup(unit)
    local index = read(UnitInRaid, unit)
    if type(index) ~= "number" or type(GetRaidRosterInfo) ~= "function" then return end
    local ok, name, _, subgroup = pcall(GetRaidRosterInfo, index)
    -- Some clients number raid members from 0; the roster counts from 1.
    if ok and name == nil and index == 0 then ok, name, _, subgroup = pcall(GetRaidRosterInfo, 1) end
    if ok and not isSecret(subgroup) and type(subgroup) == "number" then return subgroup end
end

function UnitFrame:IsMasterLooter(unit)
    local api = (C_PartyInfo and C_PartyInfo.GetLootMethod) or GetLootMethod
    if type(api) ~= "function" then return false end
    local ok, method, party, raid = pcall(api)
    if not ok or isSecret(method) or (method ~= "master" and method ~= 2) then return false end
    local looter
    if type(raid) == "number" and not isSecret(raid) then looter = "raid" .. raid
    elseif party == 0 then looter = "player"
    elseif type(party) == "number" and not isSecret(party) then looter = "party" .. party end
    return looter ~= nil and read(UnitIsUnit, unit, looter) == true
end

-- Your share of an enemy's threat (0-100), or nil.
function UnitFrame:ThreatPercent(unit)
    if read(UnitCanAttack, "player", unit) ~= true or type(UnitDetailedThreatSituation) ~= "function" then return end
    local ok, _, _, scaled = pcall(UnitDetailedThreatSituation, "player", unit)
    if ok and not isSecret(scaled) and type(scaled) == "number" then return math.max(0, math.min(100, scaled)) end
end

local function pvpLabel(frame)
    local unit = frame.unit
    local label
    if read(UnitIsPVPFreeForAll, unit) then label = "FFA"
    elseif read(UnitIsPVP, unit) then label = "PvP" end
    frame.auro.pvpTimer = nil
    if label and frame.unitToken == "player" and read(IsPVPTimerRunning) then
        local timer = SafeNumber(read(GetPVPTimer))
        if timer and timer > 0 then
            local seconds = math.ceil(timer / 1000)
            frame.auro.pvpTimer = seconds
            label = string.format("%s %d:%02d", label, math.floor(seconds / 60), seconds % 60)
        end
    end
    return label
end

-- The detail items, in Blizzard's order, joined on one line.
function UnitFrame:DetailText(frame)
    local unit, parts = frame.unit, {}
    local function add(text) if text then parts[#parts + 1] = text end end
    if option(frame, "showLevel") and not levelOnPortrait(frame) then add(levelLabel(unit, false, horned(frame))) end
    if option(frame, "showRole") then
        add(ROLES[read(UnitGroupRolesAssigned, unit) or ""])
        if type(GetPartyAssignment) == "function" then
            if read(GetPartyAssignment, "MAINTANK", unit) == true then add("Main tank") end
            if read(GetPartyAssignment, "MAINASSIST", unit) == true then add("Main assist") end
        end
    end
    if option(frame, "showLeader") then
        if read(UnitIsGroupLeader, unit) then add("Leader")
        elseif read(UnitIsGroupAssistant, unit) then add("Assist") end
        if self:IsMasterLooter(unit) then add("Looter") end
    end
    if option(frame, "showGroup") then
        local group = self:RaidGroup(unit)
        if group then add("Group " .. group) end
    end
    if option(frame, "showQuestBoss") and read(UnitIsQuestBoss, unit) then add("Quest") end
    if option(frame, "showPvP") then add(pvpLabel(frame)) else frame.auro.pvpTimer = nil end
    if option(frame, "showThreat") then
        local percent = self:ThreatPercent(unit)
        if percent then
            add("Threat " .. math.floor(percent + 0.5) .. "%")
        else
            add(THREAT_LABELS[read(UnitThreatSituation, unit) or 0])
        end
    end
    return table.concat(parts, "  ")
end

local DETAIL_KEYS = { "showLevel", "showRole", "showLeader", "showGroup", "showQuestBoss", "showPvP", "showThreat" }

function UnitFrame:ShowsDetails(frame)
    for _, key in ipairs(DETAIL_KEYS) do
        if option(frame, key) and not (key == "showLevel" and levelOnPortrait(frame)) then return true end
    end
    return false
end

-- The detail row's height under a frame with these options: its text and a
-- little room (0 when nothing is shown there).
function UnitFrame:DetailHeight(cfg, shared)
    local portrait = self:Resolve(cfg, shared, "showPortrait")
    for _, key in ipairs(DETAIL_KEYS) do
        if self:Resolve(cfg, shared, key) and not (key == "showLevel" and portrait) then return math.max(8, self:Resolve(cfg, shared, "textSize") - 1) + 3 end
    end
    return 0
end

-- The player's PvP timer counts down once a second while it runs.
local function tick(clock, elapsed)
    local state = clock.owner.auro
    state.pvpElapsed = (state.pvpElapsed or 0) + elapsed
    if state.pvpElapsed < 1 then return end
    state.pvpElapsed = 0
    UnitFrame:UpdateDetails(clock.owner)
end

-- The badge fits its text; a width the client will not give takes a guess.
local function updateBadge(frame)
    local badge = frame.levelBadge
    if not badge then return end
    local label = levelOnPortrait(frame) and frame.portrait:IsShown() and levelLabel(frame.unit, true, horned(frame))
    if not label then
        badge.text:SetText("")
        badge:Hide()
        return
    end
    badge.text:SetText(label)
    local size = math.max(8, option(frame, "textSize") - 1)
    local ok, width = pcall(badge.text.GetStringWidth, badge.text)
    if not ok or isSecret(width) or type(width) ~= "number" or width <= 0 then
        local plain = label:gsub("|T.-|t", "WW"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        width = #plain * size * 0.6
    end
    badge:SetSize(math.ceil(width) + 6, size + 4)
    badge:Show()
end
UnitFrame.UpdateLevelBadge = function(_, frame) updateBadge(frame) end

function UnitFrame:UpdateDetails(frame)
    updateBadge(frame)
    local text = frame.detailText
    if not text then return end
    local state = frame.auro
    local was = state.detailEmpty
    local shows = self:ShowsDetails(frame)
    if shows then
        text:Show()
        local line = self:DetailText(frame)
        text:SetText(line)
        state.detailEmpty = line == ""
    else
        text:SetText("")
        text:Hide()
        state.pvpTimer, state.detailEmpty = nil, true
    end
    frame.pvpClock:SetScript("OnUpdate", shows and state.pvpTimer and tick or nil)
    -- An empty row takes no room: the aura row moves up to the frame.
    if state.detailEmpty ~= was and self.PlaceAuraRow then self:PlaceAuraRow(frame) end
end

-- Status icons -----------------------------------------------------------------------------------

local ROLE_ICONS = {
    TANK = { "shield", 0.35, 0.7, 1 },
    HEALER = { "hospital", 0.3, 1, 0.55 },
    DAMAGER = { "sword", 1, 0.35, 0.3 },
}
local READY = { ready = "Interface\\RaidFrame\\ReadyCheck-Ready",
    notready = "Interface\\RaidFrame\\ReadyCheck-NotReady", waiting = "Interface\\RaidFrame\\ReadyCheck-Waiting" }
local SUMMON_ATLAS = { [1] = "Raid-Icon-SummonPending", [2] = "Raid-Icon-SummonAccepted", [3] = "Raid-Icon-SummonDeclined" }
local RESURRECT = "Interface\\RaidFrame\\Raid-Icon-Rez"
local PHASE = "Interface\\TargetingFrame\\UI-PhasingIcon"
-- Pet happiness 1 to 3: Forever's atlases (Blizzard_FrameXML/PetHappiness.lua),
-- else the old texture's thirds.
local HAPPINESS_ATLAS = { [1] = "UI-PetMad", [2] = "UI-PetNeutral", [3] = "UI-PetHappiness" }
local HAPPINESS = { [1] = { 0.375, 0.5625, 0, 0.359375 }, [2] = { 0.1875, 0.375, 0, 0.359375 },
    [3] = { 0, 0.1875, 0, 0.359375 } }
local ICON_ORDER = { "combat", "resting", "role", "state", "happiness" }

local function art(icon, texture, coords, r, g, b)
    icon:SetTexture(texture)
    if coords then icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4]) else icon:SetTexCoord(0, 1, 0, 1) end
    icon:SetVertexColor(r or 1, g or 1, b or 1, 1)
    return true
end

local function atlas(icon, name, fallback, coords)
    if name and icon.SetAtlas and pcall(icon.SetAtlas, icon, name) then
        icon:SetVertexColor(1, 1, 1, 1)
        return true
    end
    return art(icon, fallback, coords)
end

-- One state at a time, most urgent first: ready check, summon, resurrection, phase.
local function stateIcon(frame, icon)
    local unit = frame.unit
    if frame.auro.readyCheck then
        local status = READY[read(GetReadyCheckStatus, unit) or ""]
        if status then return art(icon, status) end
    end
    local summon = C_IncomingSummon and read(C_IncomingSummon.IncomingSummonStatus, unit)
    if SUMMON_ATLAS[summon] then return atlas(icon, SUMMON_ATLAS[summon], READY.waiting) end
    if read(UnitHasIncomingResurrection, unit) then return art(icon, RESURRECT) end
    if type(UnitPhaseReason) == "function" then
        if read(UnitPhaseReason, unit) ~= nil then return art(icon, PHASE) end
    elseif read(UnitInPhase, unit) == false then
        return art(icon, PHASE)
    end
    return false
end

function UnitFrame:UpdateIcons(frame)
    local icons = frame.statusIcons
    if not icons then return end
    local unit, own = frame.unit, frame.unitToken == "player"
    local combat = own and option(frame, "showCombatIcons") and (InCombatLockdown() or read(UnitAffectingCombat, "player") == true)
    local shown = {
        combat = combat and art(icons.combat, ICONS .. "swords.tga", nil, 1, 0.3, 0.25),
        resting = own and option(frame, "showCombatIcons") and not combat and read(IsResting) == true
            and art(icons.resting, ICONS .. "bedtime.tga", nil, 0.95, 0.82, 0.35),
        state = option(frame, "showStateIcons") and stateIcon(frame, icons.state),
    }
    if option(frame, "showRoleIcon") then
        local role = ROLE_ICONS[read(UnitGroupRolesAssigned, unit) or ""]
        if role then shown.role = art(icons.role, ICONS .. role[1] .. ".tga", nil, role[2], role[3], role[4]) end
    end
    if frame.unitToken == "pet" and option(frame, "showHappiness") then
        -- Forever has C_PetInfo.GetPetHappiness; older clients the global.
        local happiness = read(C_PetInfo and C_PetInfo.GetPetHappiness) or read(GetPetHappiness)
        if HAPPINESS[happiness] then
            shown.happiness = atlas(icons.happiness, HAPPINESS_ATLAS[happiness],
                "Interface\\PetPaperDollFrame\\UI-PetHappiness", HAPPINESS[happiness])
        end
    end
    -- Shown icons pack from the portrait's bottom inner corner outward,
    -- opposite the level badge; without a portrait, from the corner along
    -- the top edge.
    local right = option(frame, "portraitSide") == "RIGHT"
    local portrait = frame.portrait and option(frame, "showPortrait") and frame.portrait
    local slot = 0
    for _, key in ipairs(ICON_ORDER) do
        local icon = icons[key]
        if shown[key] then
            icon:ClearAllPoints()
            if portrait then
                local corner = right and "BOTTOMLEFT" or "BOTTOMRIGHT"
                local x = 1 + slot * 15
                icon:SetPoint(corner, portrait, corner, right and x or -x, 1)
            else
                local x = 10 + slot * 16
                icon:SetPoint("CENTER", frame, right and "TOPRIGHT" or "TOPLEFT", right and -x or x, 0)
            end
            icon:Show()
            slot = slot + 1
        else
            icon:Hide()
        end
    end
end

-- Highlights -------------------------------------------------------------------------------------

local AGGRO, TARGET = { 1, 0.15, 0.1 }, { 1, 1, 1 }
UnitFrame.HIGHLIGHT_COLORS = { aggro = AGGRO, target = TARGET }

-- One border shows the most urgent state: a debuff's type (the client-drawn
-- border of UnitFrameAuras.lua, drawn above this one), then aggro, then
-- being your target.
function UnitFrame:UpdateHighlight(frame)
    local layer = frame.highlight
    if not layer then return end
    local aggro = option(frame, "highlightAggro") and (read(UnitThreatSituation, frame.unit) or 0) >= 2
    local target = not aggro and option(frame, "highlightTarget") and frame.unitToken ~= "target"
        and read(UnitIsUnit, frame.unit, "target") == true
    local color = aggro and AGGRO or target and TARGET
    for _, edge in ipairs(layer.edges) do
        if color then edge:SetColorTexture(color[1], color[2], color[3], 1) end
        edge:SetShown(color and true or false)
    end
    layer.wash:SetShown(option(frame, "highlightMouseover") and frame.auro.mouseOver or false)
end

-- The part ------------------------------------------------------------------------------------------

local function build(frame)
    local overlay = frame.overlay
    frame.detailText = overlay:CreateFontString(nil, "OVERLAY")
    frame.detailText:SetWordWrap(false)
    local badge = CreateFrame("Frame", nil, overlay)
    engine.Skin:Flat(badge, "surface", "border")
    badge:SetFrameLevel(overlay:GetFrameLevel() + 1)
    badge.text = badge:CreateFontString(nil, "OVERLAY")
    badge.text:SetPoint("CENTER", 0, 0)
    badge.text:SetWordWrap(false)
    badge:Hide()
    frame.levelBadge = badge
    frame.pvpClock = CreateFrame("Frame", nil, frame)
    frame.pvpClock.owner = frame
    local feedback = CreateFrame("Frame", nil, overlay)
    feedback:SetAllPoints(frame.portrait or frame)
    feedback.text = feedback:CreateFontString(nil, "OVERLAY")
    feedback.text:SetPoint("CENTER")
    feedback:Hide()
    frame.feedback = feedback
    local icons = CreateFrame("Frame", nil, overlay)
    icons:SetAllPoints(frame)
    icons:SetFrameLevel(overlay:GetFrameLevel() + 2)
    frame.statusIcons = icons
    for _, key in ipairs(ICON_ORDER) do
        local icon = icons:CreateTexture(nil, "OVERLAY")
        icon:SetSize(14, 14)
        icon:Hide()
        icons[key] = icon
    end
    local layer = CreateFrame("Frame", nil, frame)
    layer:SetAllPoints(frame)
    layer:SetFrameLevel(overlay:GetFrameLevel() + 1)
    layer.wash = layer:CreateTexture(nil, "ARTWORK")
    layer.wash:SetAllPoints(frame.health)
    layer.wash:SetColorTexture(1, 1, 1, 0.12)
    layer.wash:Hide()
    layer.edges = {}
    local size = engine.Pixel:Px(2, frame)
    for i, points in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = layer:CreateTexture(nil, "OVERLAY", nil, 7)
        edge:SetColorTexture(AGGRO[1], AGGRO[2], AGGRO[3], 1)
        edge:SetPoint(points[1])
        edge:SetPoint(points[2])
        if i <= 2 then edge:SetHeight(size) else edge:SetWidth(size) end
        edge:Hide()
        layer.edges[i] = edge
    end
    frame.highlight = layer
    frame:HookScript("OnEnter", function(self)
        self.auro.mouseOver = true
        UnitFrame:UpdateHighlight(self)
    end)
    frame:HookScript("OnLeave", function(self)
        self.auro.mouseOver = false
        UnitFrame:UpdateHighlight(self)
    end)
    frame:HookScript("OnHide", function(self)
        self.pvpClock:SetScript("OnUpdate", nil)
        self.feedback:SetScript("OnUpdate", nil)
        self.feedback:Hide()
    end)
end


-- The detail row and auras under the frame, clear of its iron rim.
function UnitFrame:PlaceBelow(frame)
    local text = frame.detailText
    if text then
        local drop = -1 - (engine.Theme and engine.Theme:EdgeRoom(frame) or 0)
        text:ClearAllPoints()
        text:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 2, drop)
        text:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -2, drop)
    end
    if self.PlaceAuraRow and frame.auraRow then self:PlaceAuraRow(frame) end
end

-- The level badge on the portrait's bottom outer corner (the icons take the
-- inner one), inside a portrait border's ring rather than over it.
function UnitFrame:PlaceLevelBadge(frame)
    local badge = frame.levelBadge
    if not (badge and frame.portrait) then return end
    local right = option(frame, "portraitSide") == "RIGHT"
    local inset = engine.Theme and engine.Theme:BorderInset(frame) or 0
    local corner = right and "BOTTOMRIGHT" or "BOTTOMLEFT"
    badge:ClearAllPoints()
    badge:SetPoint(corner, frame.portrait, corner, right and -inset or inset, inset)
end

local function configure(frame)
    if not frame.detailText then build(frame) end
    local size = option(frame, "textSize")
    local text = frame.detailText
    UnitFrame:StyleText(frame, text, math.max(8, size - 1))
    frame.feedback.numberSize, frame.feedback.wordSize = size + 4, size
    UnitFrame:StyleText(frame, frame.feedback.text, size + 4)
    local right = option(frame, "portraitSide") == "RIGHT"
    text:ClearAllPoints()
    text:SetJustifyH(right and "RIGHT" or "LEFT")
    UnitFrame:StyleText(frame, frame.levelBadge.text, math.max(8, size - 1))
    UnitFrame:PlaceBelow(frame)
    UnitFrame:PlaceLevelBadge(frame)
    frame.feedback:ClearAllPoints()
    frame.feedback:SetAllPoints(frame.portrait or frame)
    if not (frame.portrait and option(frame, "showPortrait")) then frame.feedback:Hide() end
end

local function update(frame)
    UnitFrame:UpdatePortrait(frame)
    UnitFrame:UpdateDetails(frame)
    UnitFrame:UpdateIcons(frame)
    UnitFrame:UpdateHighlight(frame)
end

local function clear(frame)
    if frame.portrait then frame.portrait:SetTexture(nil) end
    if frame.levelBadge then
        frame.levelBadge.text:SetText("")
        frame.levelBadge:Hide()
    end
    if frame.detailText then
        frame.detailText:SetText("")
        frame.pvpClock:SetScript("OnUpdate", nil)
        for _, key in ipairs(ICON_ORDER) do frame.statusIcons[key]:Hide() end
        for _, edge in ipairs(frame.highlight.edges) do edge:Hide() end
    end
end

local function details(frame) UnitFrame:UpdateDetails(frame) end
local function icons(frame) UnitFrame:UpdateIcons(frame) end
local function detailsAndIcons(frame)
    UnitFrame:UpdateDetails(frame)
    UnitFrame:UpdateIcons(frame)
end
local function threat(frame)
    UnitFrame:UpdateDetails(frame)
    UnitFrame:UpdateHighlight(frame)
end
local function portrait(frame) UnitFrame:UpdatePortrait(frame) end

UnitFrame:AddPart({
    defaults = {
        showCombatFeedback = false, showLevel = false, showRole = false, showLeader = false, showGroup = false,
        showQuestBoss = false, showPvP = false, showThreat = false, showRoleIcon = false, showStateIcons = false,
        showCombatIcons = false, showHappiness = false, highlightAggro = false, highlightMouseover = false,
        highlightTarget = false,
    },
    configure = configure,
    update = update,
    clear = clear,
    unitEvents = {
        UNIT_PORTRAIT_UPDATE = portrait,
        UNIT_MODEL_CHANGED = portrait,
        UNIT_COMBAT = function(frame, _, _, action, _, amount) UnitFrame:CombatFeedback(frame, action, amount) end,
        UNIT_LEVEL = details,
        UNIT_CLASSIFICATION_CHANGED = details,
        UNIT_FACTION = details,
        UNIT_THREAT_SITUATION_UPDATE = threat,
        UNIT_THREAT_LIST_UPDATE = threat,
        UNIT_PHASE = icons,
        INCOMING_RESURRECT_CHANGED = icons,
        INCOMING_SUMMON_CHANGED = icons,
        READY_CHECK_CONFIRM = icons,
        UNIT_HAPPINESS = icons,
    },
    events = {
        GROUP_ROSTER_UPDATE = detailsAndIcons,
        PARTY_LEADER_CHANGED = details,
        PARTY_LOOT_METHOD_CHANGED = details,
        PLAYER_ROLES_ASSIGNED = detailsAndIcons,
        READY_CHECK = function(frame)
            frame.auro.readyCheck = true
            UnitFrame:UpdateIcons(frame)
        end,
        READY_CHECK_FINISHED = function(frame)
            frame.auro.readyCheck = false
            UnitFrame:UpdateIcons(frame)
        end,
        PLAYER_REGEN_DISABLED = icons,
        PLAYER_REGEN_ENABLED = icons,
        PLAYER_UPDATE_RESTING = icons,
        PLAYER_TARGET_CHANGED = function(frame) UnitFrame:UpdateHighlight(frame) end,
        PET_UI_UPDATE = icons,
    },
})

-- The Aurochs theme's badges come and go with the theme.
engine:On("AppearanceChanged", function(owner)
    if owner ~= nil then return end
    for frame in pairs(UnitFrame.all) do
        if frame.auro.active then UnitFrame:UpdateDetails(frame) end
    end
end)

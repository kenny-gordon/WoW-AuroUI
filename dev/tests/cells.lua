-- M5e step 1: the engine pieces group cells need: the builder adopting a
-- button a group header made (its unit set later by the header), core events
-- still updating a frame when a part follows them too, auras inside a
-- compact cell, the target border and the border priority, and private aura
-- anchors following the cell's unit.
-- Usage: lua dev/tests/cells.lua
local client = dofile("dev/tests/support/client.lua")

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
env.print = function() end
local state = { combat = false, errors = {}, watched = 0, unwatched = 0, target = "raid3", threat = 0,
    anchors = {}, nextAnchor = 0, containers = {} }
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return 100 end
env.C_Timer = { After = function() end }
env.UIParent = client.widget("Frame", "UIParent")
env.UIParent.width, env.UIParent.height = 1000, 600
client.install(env)
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.LibStub = function(name, silent)
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function() return false end } }
end
client.methods.SetAlpha = function(self, value) self.alpha = value end
client.methods.SetWordWrap = function() end
env.UnitExists = function(unit) return unit ~= "none" end
env.UnitHealth, env.UnitHealthMax = function() return 100 end, function() return 100 end
env.UnitHealthMissing = function() return 0 end
env.UnitPower, env.UnitPowerMax = function() return 20 end, function() return 50 end
env.UnitPowerType = function() return 0, "MANA" end
env.UnitName = function(unit) return unit end
env.GetUnitName = env.UnitName
env.UnitIsUnit = function(a, b) return a == b or (b == "target" and a == state.target) end
env.UnitIsPlayer = function() return true end
env.UnitClass = function() return "Priest", "PRIEST" end
env.UnitReaction = function() return 5 end
env.UnitIsConnected = function() return true end
env.UnitThreatSituation = function() return state.threat end
env.UnitCanAssist = function() return true end
for _, query in ipairs({ "UnitIsTapDenied", "UnitIsGhost", "UnitIsFeignDeath", "UnitIsDeadOrGhost",
    "UnitIsAFK", "UnitIsDND" }) do
    env[query] = function() return false end
end
env.RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 } }
env.PowerBarColor = { MANA = { r = 0, g = 0, b = 1 } }
env.UnitCastingInfo, env.UnitChannelInfo = function() end, function() end
env.RegisterUnitWatch = function(frame) state.watched = state.watched + 1; frame:Show() end
env.UnregisterUnitWatch = function() state.unwatched = state.unwatched + 1 end
env.RegisterAttributeDriver, env.UnregisterAttributeDriver = function() end, function() end
env.CreateColor = function(r, g, b, a) return { r, g, b, a } end
env.C_UnitAuras = {
    AddPrivateAuraAnchor = function(args)
        -- Required in the client's AddPrivateAuraAnchorArgs; a missing field errors.
        assert(type(args.isContainer) == "boolean", "isContainer is required")
        state.nextAnchor = state.nextAnchor + 1
        state.anchors[state.nextAnchor] = args
        return state.nextAnchor
    end,
    RemovePrivateAuraAnchor = function(id) state.anchors[id] = nil end,
}
local createFrame = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local frame = createFrame(kind, name, parent, template)
    if kind ~= "AuraContainer" then return frame end
    frame.groups, frame.layouts = {}, {}
    function frame:SetUnit(unit) self.auraUnit = unit end
    function frame:AddAuraGroup(key, filter, opts) self.groups[key] = { filter = filter, opts = opts } end
    function frame:SetFlowLayoutAnchorPoint(point) self.flowAnchor = point end
    function frame:SetFlowLayoutGrowthDirection(a, b) self.growth = { a, b } end
    function frame:SetFlowLayoutMaximumLineSize(size) self.lineSize = size end
    function frame:SetAuraGroupLayout(key, layout) self.layouts[key] = layout end
    state.containers[#state.containers + 1] = frame
    return frame
end
env.AuraContainerSortMethod = { Expiration = "expiration", Name = "name", AuraInstanceIDOnly = "id" }
env.AuraContainerSortDirection = { Normal = "normal", Reverse = "reverse" }
env.AnchorUtil = { FlowDirection = { Left = "left", Right = "right", Down = "down" } }
env.Enum = { CustomAuraButtonDispelTypeTextureStyle = { PreserveAsset = 1 } }

local engine = {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    local chunk
    if setfenv then
        chunk = assert(loadfile("AuroEngine/" .. file .. ".lua"))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile("AuroEngine/" .. file .. ".lua", "t", env))
    end
    chunk("AuroEngine", engine)
end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
local UnitFrame = engine.UnitFrame

local function near(a, b) return math.abs(a - b) < 0.001 end
-- The header assigns units as secure code, in combat too.
local function setUnit(frame, unit)
    client.lockdown:AsBlizzard(function()
        frame:SetAttribute("unit", unit)
        frame.scripts.OnAttributeChanged(frame, "unit", unit)
    end)
end

-- A header's button: adopted with no unit, shown by the header ------------------------------------

local header = env.CreateFrame("Frame", "TestHeader", env.UIParent, "SecureGroupHeaderTemplate")
local button = env.CreateFrame("Button", "TestHeaderUnitButton1", header, "SecureUnitButtonTemplate")
local updates = 0
local cell = UnitFrame:Adopt("Test", button, nil, { watch = false, onUpdate = function() updates = updates + 1 end })
assert(cell == button and cell.unit == "none" and cell.unitToken == "none")
assert(cell:GetAttribute("unit") == nil, "the header sets the unit")
assert(cell:GetAttribute("*type1") == "target" and cell:GetAttribute("*type2") == "togglemenu")
local cfg = { width = 104, height = 40, powerHeight = 3, buffCount = 3, debuffCount = 3, auraSize = 14,
    auraPlacement = "inside", highlightTarget = true, highlightAggro = true, dispelHighlight = true,
    privateAuras = 2, privateAuraSize = 16 }
UnitFrame:Configure(cell, cfg, {})
UnitFrame:Activate(cell)
assert(state.watched == 0, "the header shows and hides its buttons, not unit watching")
-- The header assigns a member; the frame follows, events and all.
cell:Show()
setUnit(cell, "raid3")
assert(cell.unit == "raid3" and cell.unitToken == "none" and cell.events.UNIT_HEALTH == "raid3")
-- And reassigns it, in combat too.
state.combat = true
setUnit(cell, "raid5")
assert(cell.unit == "raid5" and cell.events.UNIT_HEALTH == "raid5")
state.combat = false
setUnit(cell, "raid3")
-- Someone leaves in combat: the next member becomes raid3. The header sets
-- the same token again, so only the roster event can redraw the cell.
local members = { raid3 = "Aldric", raid4 = "Brenna" }
local unitName, getUnitName = env.UnitName, env.GetUnitName
env.UnitName = function(unit) return members[unit] or unit end
env.GetUnitName = env.UnitName
UnitFrame:Update(cell)
assert(cell.nameText.text == "Aldric", tostring(cell.nameText.text))
assert(cell.events.GROUP_ROSTER_UPDATE, "a group cell follows the roster")
state.combat = true
members.raid3, members.raid4 = "Brenna", nil
setUnit(cell, "raid3")
cell.scripts.OnEvent(cell, "GROUP_ROSTER_UPDATE")
assert(cell.nameText.text == "Brenna", "the cell kept the member who left: " .. tostring(cell.nameText.text))
-- A hidden cell waits for its OnShow.
client.lockdown:AsBlizzard(function() cell:Hide() end)
members.raid3 = "Corin"
cell.scripts.OnEvent(cell, "GROUP_ROSTER_UPDATE")
assert(cell.nameText.text == "Brenna", "a hidden cell redrew")
client.lockdown:AsBlizzard(function() cell:Show() end)
assert(cell.nameText.text == "Corin", "the cell did not redraw when shown")
state.combat = false
env.UnitName, env.GetUnitName = unitName, getUnitName
UnitFrame:Update(cell)

-- Auras inside the cell: debuffs from the left, buffs from the right --------------------------------

local health = cell.auro
local size = math.min(14, health.healthHeight - 2)
local half = math.floor(((health.healthWidth - 2) / 2 + 1) / (size + 1))
assert(half >= 3, "three a side fit a 104-wide cell")
local row = cell.auraRow
assert(row.points[1][1] == "BOTTOMLEFT" and row.points[1][2] == cell.health and row.points[2][1] == "BOTTOMRIGHT")
assert(near(row.height, size) and UnitFrame:AuraRoom(cfg, {}) == 0, "no room taken below a compact cell")
local set = cell.auro.auraSet
assert(#set == 2)
local left, right = set[1], set[2]
assert(left.groups.debuffs.filter == "HARMFUL" and left.groups.debuffs.opts.maxFrameCount == 3 and not left.groups.buffs)
assert(right.groups.buffs.filter == "HELPFUL" and right.groups.buffs.opts.maxFrameCount == 3)
assert(left.flowAnchor == "TOPLEFT" and left.growth[1] == "right" and right.flowAnchor == "TOPRIGHT"
    and right.growth[1] == "left")
assert(near(left.lineSize, half * (size + 1) - 1) and near(left.layouts.debuffs.elementWidth, size))
assert(left.auraUnit == "raid3" and right.auraUnit == "raid3")
-- More icons than fit a side are capped at the side.
cfg.debuffCount = 40
UnitFrame:Configure(cell, cfg, {})
assert(cell.auro.auraSet[1].groups.debuffs.opts.maxFrameCount == half)
cfg.debuffCount = 3
UnitFrame:Configure(cell, cfg, {})
assert(cell.auro.auraSet[1] == left, "the earlier set is reused")
-- The header reassigning the cell moves the rows with it.
setUnit(cell, "raid7")
assert(left.auraUnit == "raid7" and right.auraUnit == "raid7")
setUnit(cell, "raid3")
-- Below the frame instead: one container, room below.
cfg.auraPlacement = "below"
UnitFrame:Configure(cell, cfg, {})
assert(#cell.auro.auraSet == 1 and left.hidden and right.hidden and UnitFrame:AuraRoom(cfg, {}) > 0)
assert(cell.auraRow.points[1][1] == "TOPLEFT" and cell.auraRow.points[1][3] == "BOTTOMLEFT")
cfg.auraPlacement = "inside"
UnitFrame:Configure(cell, cfg, {})
assert(cell.auro.auraSet[1] == left and not left.hidden)

-- Borders: debuff type first (drawn above), then aggro, then your target ------------------------------

local edges = cell.highlight.edges
UnitFrame:Update(cell)
assert(not edges[1].hidden and edges[1].colorTexture[1] == 1 and edges[1].colorTexture[2] == 1, "white: your target")
state.threat = 3
UnitFrame:Update(cell)
assert(not edges[1].hidden and near(edges[1].colorTexture[2], 0.15), "red: aggro comes before target")
state.threat = 0
state.target = "raid9"
cell.scripts.OnEvent(cell, "PLAYER_TARGET_CHANGED")
assert(edges[1].hidden, "no longer your target")
state.target = "raid3"
cell.scripts.OnEvent(cell, "PLAYER_TARGET_CHANGED")
assert(not edges[1].hidden)
assert(cell.dispelBorder:GetFrameLevel() > cell.highlight:GetFrameLevel(), "the debuff type draws on top")
-- The target frame itself never shows a target border.
local target = UnitFrame:Create("Test", "TestTarget", "target", { onUpdate = function() updates = updates + 1 end })
UnitFrame:Configure(target, { highlightTarget = true }, {})
UnitFrame:Activate(target)
assert(target.highlight.edges[1].hidden)
-- Its own target change still updates it in full, though a part follows the event too.
local before = updates
target.scripts.OnEvent(target, "PLAYER_TARGET_CHANGED")
assert(updates == before + 1, "a core event still updates the frame")
-- A frame that does not follow the target is not updated in full by it.
before = updates
cell.scripts.OnEvent(cell, "PLAYER_TARGET_CHANGED")
assert(updates == before)

-- Private auras: anchors for the cell's unit ------------------------------------------------------------

local function live()
    local list = {}
    for id, args in pairs(state.anchors) do list[#list + 1] = { id = id, args = args } end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end
local holder = cell.privateAuras
assert(holder and not holder.hidden and holder.points[1][1] == "CENTER" and holder.points[1][2] == cell.health)
local anchors = live()
assert(#anchors == 2 and anchors[1].args.unitToken == "raid3" and anchors[2].args.auraIndex == 2)
assert(anchors[1].args.parent == holder.slots[1] and anchors[1].args.showCountdownFrame == true)
assert(near(anchors[1].args.iconInfo.iconWidth, math.min(16, health.healthHeight - 2)))
-- The header reassigns the cell: the anchors follow the new unit.
setUnit(cell, "raid5")
anchors = live()
assert(#anchors == 2 and anchors[1].args.unitToken == "raid5")
-- Hidden: no anchors; shown again: back.
cell:Hide()
assert(#live() == 0)
cell:Show()
assert(#live() == 2 and live()[1].args.unitToken == "raid5")
-- Off: removed and hidden.
cfg.privateAuras = 0
UnitFrame:Configure(cell, cfg, {})
assert(#live() == 0 and holder.hidden)

-- Fitted text: the line above the inside auras --------------------------------------------------------

cfg.textSize = 12
UnitFrame:Configure(cell, cfg, {})
local hh = health.healthHeight
local room = hh - math.min(14, hh - 2) - 2
assert(room >= 10 and health.textTop and near(health.textY, -(1 + room / 2)), "the top line above the auras")
local namePoint = cell.nameText.points[1]
assert(namePoint[1] == "LEFT" and namePoint[2] == cell.health and namePoint[3] == "TOPLEFT" and near(namePoint[5], health.textY))
local valuePoint = cell.valueText.points[1]
assert(valuePoint[1] == "RIGHT" and valuePoint[3] == "TOPRIGHT" and valuePoint[4] == -4)
assert(cell.nameText.font[2] == 12 and not cell.nameText.hidden)
-- A big text size shrinks to the room above the auras.
cfg.textSize = 18
cfg.height = 34
UnitFrame:Configure(cell, cfg, {})
room = health.healthHeight - math.min(14, health.healthHeight - 2) - 2
assert(health.textTop and near(cell.nameText.font[2], math.min(18, room)) and cell.nameText.font[2] < 18)
-- Without inside auras the text stays centred, fitted to the bar.
cfg.buffCount, cfg.debuffCount = 0, 0
UnitFrame:Configure(cell, cfg, {})
assert(not health.textTop and cell.nameText.points[1][3] == "LEFT" and cell.valueText.points[1][3] == "RIGHT")
assert(near(cell.nameText.font[2], math.min(18, health.healthHeight - 2)))
cfg.buffCount, cfg.debuffCount = 3, 3
-- A bar too short for the minimum hides the text rather than shrink it further.
cfg.height, cfg.powerHeight, cfg.textSize = 16, 6, 12
UnitFrame:Configure(cell, cfg, {})
assert(health.textHidden and cell.nameText.hidden and cell.valueText.hidden and cell.nameText.font[2] == 10)
-- A status after that keeps the hidden value hidden.
UnitFrame:Update(cell)
assert(cell.valueText.hidden)
-- Too little room above the auras: centred over them instead of hidden.
cfg.height, cfg.powerHeight = 24, 0
UnitFrame:Configure(cell, cfg, {})
assert(not health.textHidden and not health.textTop and not cell.nameText.hidden and not cell.valueText.hidden)
-- Fitting off: the asked size, centred.
cfg.fitText, cfg.height, cfg.powerHeight, cfg.textSize = false, 16, 6, 14
UnitFrame:Configure(cell, cfg, {})
assert(not health.textHidden and not health.textTop and cell.nameText.font[2] == 14)
cfg.fitText, cfg.height, cfg.powerHeight, cfg.textSize = nil, 40, 3, 12
UnitFrame:Configure(cell, cfg, {})
assert(health.textTop and not cell.nameText.hidden)

-- The debuff type badge: client-painted, on the same button as the border --------------------------------

local function spawn(container)
    local group = container.groups.dispel
    local button = env.CreateFrame("Button", nil, container)
    function button:AddDispelTypeTexture(texture, info)
        self.dispel = self.dispel or {}
        self.dispel[#self.dispel + 1] = { texture, info }
    end
    group.opts.initializeFrame(button)
    return button
end
local plain = cell.dispelBorder.containers.HARMFUL
assert(plain and not plain.hidden, "the border alone keeps its key")
cfg.dispelBadge = true
UnitFrame:Configure(cell, cfg, {})
local both = cell.dispelBorder.containers["HARMFUL+badge"]
assert(both and not both.hidden and plain.hidden and both.auroUnit == "raid5")
local painted = spawn(both)
assert(#painted.dispel == 6, "four edges, the outline and the square")
local square, outline = painted.auro.badge, painted.auro.badgeOutline
assert(painted.dispel[5][1] == outline and painted.dispel[6][1] == square)
assert(painted.dispel[5][2].customDispelColorMap.Magic[4] == 1 and painted.dispel[5][2].customDispelColorMap.Magic[1] == 0,
    "a black outline")
assert(near(painted.dispel[6][2].customDispelColorMap.Magic[3], 1) and painted.dispel[6][2].showWithoutDispelType == false)
local px = engine.Pixel:Px(1, cell)
assert(outline.points[1][1] == "TOPRIGHT" and outline.points[1][2] == cell.health and near(outline.points[1][5], -px))
assert(UnitFrame:BadgeSize(40) == 10 and UnitFrame:BadgeSize(26) == 7 and UnitFrame:BadgeSize(16) == 6)
assert(near(square.width, engine.Pixel:Px(10, cell)))
-- The value text moves left of the badge.
assert(cell.valueText.points[1][4] == -(4 + UnitFrame:BadgeInset(cell)) and UnitFrame:BadgeInset(cell) == 14)
-- The badge without the border; resized with the frame.
cfg.dispelHighlight, cfg.height = false, 26
UnitFrame:Configure(cell, cfg, {})
local alone = cell.dispelBorder.containers["HARMFUL-border+badge"]
assert(alone and not alone.hidden and both.hidden and #spawn(alone).dispel == 2)
assert(near(square.width, engine.Pixel:Px(7, cell)), "badges made earlier follow the size")
-- Neither: no container, the value text back at the edge.
cfg.dispelBadge = false
UnitFrame:Configure(cell, cfg, {})
assert(alone.hidden and cell.auro.dispelContainer == nil and cell.valueText.points[1][4] == -4)
cfg.dispelHighlight, cfg.height = true, 40
UnitFrame:Configure(cell, cfg, {})

-- Deactivating a header's button leaves unit watching alone.
UnitFrame:Deactivate(cell)
assert(state.unwatched == 0)
assert(#state.errors == 0, tostring(state.errors[1]))

print("AuroEngine: adopted header buttons, core events with parts, auras inside compact cells, "
    .. "target and aggro borders, private aura anchors, fitted text and the debuff type badge passed")

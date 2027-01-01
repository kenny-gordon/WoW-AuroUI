-- M5e: AuroFrames' group grids. The party, raid and main tanks on Blizzard's
-- secure group headers, their pets, and the boss frames with their aligned line:
-- every button made out of combat and adopted by the builder, members and
-- sorting from the header (in combat too), the header's attributes from the
-- settings, the Cleaner hand-off, capabilities, the layout entry and the
-- preview, repair, combat deferral and turning the module off.
-- Usage: lua dev/tests/groups.lua
local client = dofile("dev/tests/support/client.lua")

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
env.print = function() end
local state = { combat = false, errors = {}, now = 100 }
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return state.now end
env.C_Timer = { After = function() end }
env.UIParent = client.widget("Frame", "UIParent")
env.UIParent.width, env.UIParent.height = 1000, 600
local created = client.install(env)
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.LibStub = function(name, silent)
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function() return false end } }
end
client.methods.SetAlpha = function(self, value) self.alpha = value end
client.methods.SetWordWrap = function() end
client.methods.RegisterForClicks = function(self, ...) self.clicks = { ... } end
env.UnitHealth, env.UnitHealthMax = function() return 100 end, function() return 100 end
env.UnitHealthMissing = function() return 0 end
env.UnitPower, env.UnitPowerMax = function() return 20 end, function() return 50 end
env.UnitPowerType = function() return 0, "MANA" end
env.UnitName = function(unit) return unit end
env.GetUnitName = env.UnitName
env.UnitIsUnit = function(a, b) return a == b end
env.UnitIsPlayer = function() return true end
env.UnitClass = function() return "Priest", "PRIEST" end
env.UnitReaction = function() return 5 end
env.UnitIsConnected = function() return true end
env.UnitCanAssist = function() return true end
for _, query in ipairs({ "UnitIsTapDenied", "UnitIsGhost", "UnitIsFeignDeath", "UnitIsDeadOrGhost",
    "UnitIsAFK", "UnitIsDND" }) do
    env[query] = function() return false end
end
env.RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
env.PowerBarColor = { MANA = { r = 0, g = 0, b = 1 } }
env.UnitCastingInfo, env.UnitChannelInfo = function() end, function() end
env.RegisterUnitWatch = function(frame) frame.watched = true; frame:Show() end
env.UnregisterUnitWatch = function(frame) frame.watched = false end
env.RegisterAttributeDriver, env.UnregisterAttributeDriver = function() end, function() end
env.CreateColor = function(r, g, b, a) return { r, g, b, a } end
for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "BuffFrame", "DebuffFrame",
    "PartyFrame", "CompactPartyFrame", "CompactRaidFrameContainer", "BossTargetFrameContainer", "Boss1TargetFrame",
    "ArenaEnemyFramesContainer" }) do
    env[name] = client.widget("Frame", name, env.UIParent)
end

-- Secure snippets run here as plain Lua, with frame references, so the boss
-- line's state handler can be followed.
env.SecureHandlerExecute = function(frame, body)
    client.lockdown:AsBlizzard(assert(client.compile("local self = ...\n" .. body, "snippet", env)), frame)
end
client.methods.SetFrameRef = function(self, key, frame) self.refs = self.refs or {}; self.refs[key] = frame end
client.methods.GetFrameRef = function(self, key) return self.refs and self.refs[key] end
local function runState(handler, state, value)
    local body = handler.attributes["_onstate-" .. state]
    client.lockdown:AsBlizzard(assert(client.compile("local self, stateid, newstate = ...\n" .. body, "state", env)),
        handler, state, value)
end
local bosses, carriers, place = {}, {}, "none"
env.IsInInstance = function() return place ~= "none", place end
env.UnitGUID = function(unit) return carriers[unit] and "Player-" .. carriers[unit].name or nil end
env.UnitFactionGroup = function(unit) return carriers[unit] and carriers[unit].side end
env.UnitExists = function(unit)
    if unit and unit:find("^arena") then return carriers[unit] ~= nil and carriers[unit].seen == true end
    if unit and unit:find("^boss") then return bosses[unit] == true end
    return unit ~= nil and unit ~= "none"
end

-- Client-drawn aura rows, as cells.lua.
local createFrame = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local frame = createFrame(kind, name, parent, template)
    if kind ~= "AuraContainer" then return frame end
    function frame:SetUnit(unit) self.auraUnit = unit end
    return frame
end
env.AuraContainerSortMethod = { Expiration = "expiration", Name = "name", AuraInstanceIDOnly = "id" }
env.AuraContainerSortDirection = { Normal = "normal", Reverse = "reverse" }
env.AnchorUtil = { FlowDirection = { Left = "left", Right = "right", Down = "down" } }
env.Enum = { CustomAuraButtonDispelTypeTextureStyle = { PreserveAsset = 1 } }
env.C_UnitAuras = { AddPrivateAuraAnchor = function() return 1 end, RemovePrivateAuraAnchor = function() end }

local function load(path, addon, namespace)
    local chunk
    if setfenv then
        chunk = assert(loadfile(path))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile(path, "t", env))
    end
    chunk(addon, namespace)
end
local engine, frames = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
for _, file in ipairs({ "Frame", "Cast", "PlayerAuras", "ClassResources", "Groups", "Bosses", "FlagCarriers", "RaidTools", "Fader", "Core" }) do
    load("AuroFrames/" .. file .. ".lua", "AuroFrames", frames)
end
-- Another group addon that could take the party over.
local other = 0
engine:RegisterModule("OtherGroups", { enabledByDefault = false, provides = { partyFrames = 200 }, setup = function() end,
    onEnable = function() other = other + 1 end, onDisable = function() end })
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")

local function set(key, value)
    local ok, failure = engine:SetOption("AuroFrames", key, value)
    assert(ok, failure)
end
local function afterCombat()
    state.combat = false
    engine.events.scripts.OnEvent(engine.events, "PLAYER_REGEN_ENABLED")
end
local hidden = engine.Cleaner.hiddenParent
local function shownCells(header)
    local list = {}
    for _, cell in ipairs(header.cells) do
        if not cell.hidden then list[#list + 1] = cell.unit end
    end
    return table.concat(list, ",")
end

-- Off: nothing built ----------------------------------------------------------------------------

assert(not env.AuroFramesPartyHeader and not env.AuroFramesRaidHeader1, "nothing while AuroFrames is off")
assert(env.PartyFrame:GetParent() == env.UIParent)

-- On: one header, five adopted buttons, Blizzard's party parked -----------------------------------

assert(engine:SetModuleEnabled("AuroFrames", true))
local header, party = env.AuroFramesPartyHeader, env.AuroFramesParty
assert(party and party:GetParent() == env.UIParent and party.template == nil, "a plain container")
assert(header and header.template == "SecureGroupHeaderTemplate" and header:GetParent() == party)
assert(header.attributes.template == "SecureUnitButtonTemplate" and header.attributes.templateType == "Button")
assert(#header.cells == 5, "every button made up front, out of combat")
for i, cell in ipairs(header.cells) do
    assert(cell == header.attributes["child" .. i] and cell.auro and cell.auro.owner == "AuroFrames")
    assert(cell.template == "SecureUnitButtonTemplate" and cell:GetParent() == header)
    assert(not cell.watched, "the header shows and hides its buttons")
    assert(cell.width == 140 and cell.height == 40, "the default party cell")
    assert(engine.ClickFrames:IsRegistered(cell), "click-casting binds the cells")
end
assert(header.attributes.startingIndex == 1, "the starting index trick is undone")
assert(party.drivers.visibility == "[group:raid] hide; show" and not party.hidden and not header.hidden)
assert(env.PartyFrame:GetParent() == hidden and env.CompactPartyFrame:GetParent() == hidden)
-- The saved spot (Aurochs): 4 in from the left edge, its top 269 above the middle; the header at its top left.
assert(party.points[1][1] == "TOPLEFT" and party.points[1][3] == "LEFT" and party.points[1][4] == 4 and party.points[1][5] == 269)
assert(header.points[1][1] == "TOPLEFT" and header.points[1][2] == party and header.points[1][4] == 0)

-- Solo: no cell, as "show while solo" is off.
assert(header.attributes.showSolo == false and header.attributes.showPlayer == true)
assert(shownCells(header) == "", shownCells(header))

-- Attributes: a column growing down, party order, room for each cell's aura
-- rows (6 buffs and 3 debuffs at 16: two rows, 34) plus 2 spacing.
local a = header.attributes
assert(a.point == "TOP" and a.xOffset == 0 and a.yOffset == -36, tostring(a.yOffset))
assert(a.sortMethod == "INDEX" and a.groupBy == nil and a.unitsPerColumn == 5 and a.maxColumns == 1)
assert(a.showParty == true and a.showRaid == false)

-- Cell defaults: everyone's buffs, the borders, tooltips out of combat.
local db = frames.db.units.party
assert(db.buffCount == 6 and db.debuffCount == 3 and db.auraSize == 16 and not db.onlyMyBuffs and not db.shortBuffs)
assert(db.highlightTarget and db.highlightAggro and db.highlightMouseover and db.dispelOnlyMine)
assert(db.tooltip == "notCombat" and not db.showPortrait and db.showRoleIcon and db.privateAuras == 2)
assert(db.rangeAlpha == 45 and db.powerFilter == "all" and db.arrangement == nil)
assert(header.cells[1].auro.cfg == db)
-- Step 6: the debuff type badge off, text fitted (not below 8); pets and
-- bosses have no badge.
assert(db.dispelBadge == false and db.fitText == true and db.minTextSize == 8)
-- The name over the health numbers, on two lines of smaller text; the raid,
-- main tanks and bosses keep one line and show only missing health, and so do
-- party pets.
assert(db.twoLineText and db.textSize == 11 and db.healthFormat == "currentMax")
assert(header.cells[1].auro.twoLines and header.cells[1].auro.textSize == 11, "the party cell has room for two lines")
for _, unit in ipairs({ "raid", "maintank", "boss" }) do
    local other = frames.db.units[unit]
    assert(not other.twoLineText and other.healthFormat == "missing" and other.minTextSize == 10, unit)
end
do
    local pet = frames:PetConfig(frames.groups[1], db)
    assert(pet.healthFormat == "missing" and pet.twoLineText == false)
end
assert(frames.db.units.boss.dispelBadge == nil and frames.db.units.player.dispelBadge == nil)
assert(frames:PetConfig(frames.groups[1], db).dispelBadge == false)

-- Members ---------------------------------------------------------------------------------------

-- A party forms: the header gives the cells their units, the player first.
env.groupRoster = { "party1", "party2" }
header:Update()
assert(shownCells(header) == "player,party1,party2", shownCells(header))
local cell = header.cells[2]
assert(cell.unit == "party1" and cell.events.UNIT_HEALTH == "party1")
-- A member joins in combat: the header does it all, the cells follow.
state.combat = true
env.groupRoster = { "party1", "party2", "party3", "party4" }
header:Update()
assert(shownCells(header) == "player,party1,party2,party3,party4")
assert(header.cells[5].unit == "party4" and header.cells[5].events.UNIT_HEALTH == "party4")
state.combat = false
-- Someone leaves: the spare cell hides.
env.groupRoster = { "party1", "party2", "party3" }
header:Update()
assert(shownCells(header) == "player,party1,party2,party3" and header.cells[5].hidden)

-- Settings become header attributes -------------------------------------------------------------

local before = header.updates
set("units.party.growth", "right")
assert(a.point == "LEFT" and a.xOffset == 2 and a.yOffset == 0, "side by side needs only the spacing")
assert(header.updates > before, "the header runs its own update")
set("units.party.growth", "up")
assert(a.point == "BOTTOM" and a.yOffset == 36)
assert(header.points[1][1] == "BOTTOMLEFT", "growing up holds to the bottom of its box")
set("units.party.growth", "down")
set("units.party.sort", "name")
assert(a.sortMethod == "NAME" and a.groupBy == nil)
set("units.party.sort", "role")
assert(a.sortMethod == "INDEX" and a.groupBy == "ASSIGNEDROLE" and a.groupingOrder == "TANK,HEALER,DAMAGER,NONE")
set("units.party.sort", "index")
assert(a.groupBy == nil and a.groupingOrder == nil)
set("units.party.showPlayer", false)
assert(a.showPlayer == false and shownCells(header) == "party1,party2,party3")
set("units.party.showPlayer", true)
-- Fewer aura rows: less room between cells.
set("units.party.debuffCount", 0)
assert(a.yOffset == -19, tostring(a.yOffset))
set("units.party.auraPlacement", "inside")
assert(a.yOffset == -2, "auras inside the cell take no room below it")
set("units.party.auraPlacement", "below")
set("units.party.debuffCount", 3)
set("units.party.width", 150)
assert(header.cells[1].width == 150)
set("units.party.width", 140)

-- Settings wait for combat to end.
state.combat = true
engine:SetOption("AuroFrames", "units.party.spacing", 6)
assert(a.yOffset == -36, "nothing changes in combat")
afterCombat()
assert(a.yOffset == -40)
set("units.party.spacing", 2)

-- The layout entry and the preview ----------------------------------------------------------------

local entry = engine.Layout:GetEntry("AuroFrames:party")
assert(entry and entry.spec.label == "Party")
local width, height = entry.spec.size()
assert(width == 140 and height == 5 * 40 + 4 * 36, tostring(height))
assert(engine.Layout:SetUnlocked(true))
local preview = frames.grids.party.preview
assert(preview and not preview.hidden and #preview.cells == 5)
assert(preview.width == 140 and preview.height == 344)
assert(preview.cells[2].points[1][1] == "TOPLEFT" and preview.cells[2].points[1][5] == -(40 + 36))
assert(preview.cells[1].text.text == "Party 1")
-- The badge on: the second sample shows a magic one, and the cells get it.
set("units.party.dispelBadge", true)
assert(preview.cells[2].badge and not preview.cells[2].badge.hidden and not preview.cells[1].badge)
assert(preview.cells[2].badge.width == 10 and preview.cells[2].badgeOutline.width == 12)
local badged = header.cells[1].dispelBorder.containers["HARMFUL|RAID+badge"]
assert(badged and not badged.hidden, "the cells' border container now draws the badge too")
set("units.party.dispelBadge", false)
assert(preview.cells[2].badge.hidden and preview.cells[2].badgeOutline.hidden and badged.hidden)
assert(engine.Layout:SetOffset(entry, "y", 240))
assert(frames.db.positions.party.y == 240 and party.points[1][5] == 240 and preview.points[1][5] == 240)
assert(engine.Layout:SetOffset(entry, "y", 269))
assert(engine.Layout:SetUnlocked(false))
assert(preview.hidden, "the preview goes with the layout editor")

-- Blizzard Classic and Modern: party and raid hang at the top left, the main
-- tanks under them; party cells take Blizzard's party cell size, drawn flat.
local flatWidth, flatHeight = header.cells[1].width, header.cells[1].height
for _, name in ipairs({ "classic", "modern" }) do
    assert(engine.Layout:ApplyLayout(name))
    local spot = frames.db.positions.party
    assert(spot.point == "TOPLEFT" and spot.relPoint == "TOPLEFT" and spot.x == 22 and spot.y == -147)
    assert(party.points[1][1] == "TOPLEFT" and party.points[1][3] == "TOPLEFT" and party.points[1][5] == -147)
    assert(frames.db.positions.raid.y == -147 and frames.db.positions.maintank.x == 170)
    local cell = header.cells[1]
    assert(cell.width == 120 and cell.height == 53 and cell.auro.art == nil and cell.artHolder == nil)
    assert(frames:UnitConfig("raid", frames.db) == frames.db.units.raid, "raid frames stay flat")
end
assert(engine.Layout:ApplyLayout("aurochs"))
assert(header.cells[1].width == flatWidth and header.cells[1].height == flatHeight)
local spot = frames.db.positions.party
assert(spot.point == "TOPLEFT" and spot.relPoint == "LEFT" and spot.x == 4 and spot.y == 269)
assert(party.points[1][3] == "LEFT" and party.points[1][5] == 269)

-- Frame types -------------------------------------------------------------------------------------

set("units.party.display", "blizzard")
assert(party.hidden and not party.drivers.visibility, "no driver to show it again")
for _, each in ipairs(header.cells) do
    assert(not engine.UnitFrame:IsActive(each) and next(each.events) == nil)
    assert(not engine.ClickFrames:IsRegistered(each))
end
assert(env.PartyFrame:GetParent() == env.UIParent and env.CompactPartyFrame:GetParent() == env.UIParent)
assert(not entry.spec.isActive(), "no mover for Blizzard's frames")
set("units.party.display", "hidden")
assert(party.hidden and env.PartyFrame:GetParent() == hidden)
set("units.party.display", "both")
assert(not party.hidden and env.PartyFrame:GetParent() == env.UIParent)
set("units.party.display", "auro")
assert(not party.hidden and env.PartyFrame:GetParent() == hidden and #header.cells == 5)
assert(engine.UnitFrame:IsActive(header.cells[1]) and header.cells[2].events.UNIT_HEALTH == "party1")
assert(shownCells(header) == "player,party1,party2,party3")

-- Another group addon takes the party over, and gives it back ---------------------------------------

assert(engine:SetModuleEnabled("OtherGroups", true) and other == 1)
assert(not frames:OwnsGroup(frames.groups[1]))
assert(party.hidden and not engine.UnitFrame:IsActive(header.cells[1]))
assert(env.PartyFrame:GetParent() == env.UIParent, "AuroFrames lets go of Blizzard's party")
assert(not env.AuroFramesRaid.hidden or env.AuroFramesRaid.drivers.visibility, "the raid is still AuroFrames'")
assert(not entry.spec.isActive())
assert(engine:SetModuleEnabled("OtherGroups", false))
assert(frames:OwnsGroup(frames.groups[1]) and not party.hidden and env.PartyFrame:GetParent() == hidden)

-- The raid: eight headers, one a raid group --------------------------------------------------------

local raid = env.AuroFramesRaid
assert(raid and raid:GetParent() == env.UIParent and raid.drivers.visibility == "[group:raid] show; hide")
assert(raid.hidden, "not in a raid")
assert(env.CompactRaidFrameContainer:GetParent() == hidden, "Blizzard's raid frames parked")
assert(raid.points[1][1] == "TOPLEFT" and raid.points[1][3] == "LEFT" and raid.points[1][4] == 4 and raid.points[1][5] == 205)
local raidHeaders = {}
for i = 1, 8 do
    local each = env["AuroFramesRaidHeader" .. i]
    raidHeaders[i] = each
    assert(each and each:GetParent() == raid and #each.cells == 5)
    local ra = each.attributes
    assert(ra.groupFilter == tostring(i) and ra.showRaid == true and ra.showParty == false and ra.showPlayer == true)
    -- Each group a column of five, side by side: 104 wide, 2 spacing, the
    -- auras inside the cells.
    assert(ra.point == "TOP" and ra.xOffset == 0 and ra.yOffset == -2 and ra.unitsPerColumn == 5 and ra.maxColumns == 1)
    assert(each.points[1][1] == "TOPLEFT" and each.points[1][2] == raid and each.points[1][4] == (i - 1) * 106
        and each.points[1][5] == 0, tostring(each.points[1][4]))
end
local rdb = frames.db.units.raid
assert(rdb.width == 104 and rdb.height == 40 and rdb.powerHeight == 3 and rdb.auraPlacement == "inside")
assert(rdb.onlyMyBuffs and rdb.shortBuffs and rdb.auraSize == 14 and rdb.powerFilter == "healers" and rdb.rangeAlpha == 45)
local raidCell = raidHeaders[1].cells[1]
assert(raidCell.width == 104 and raidCell.height == 40 and raidCell.auro.cfg == rdb)
local raidEntry = engine.Layout:GetEntry("AuroFrames:raid")
width, height = raidEntry.spec.size()
assert(width == 8 * 104 + 7 * 2 and height == 5 * 40 + 4 * 2, width .. " x " .. height)

-- Entering a raid: the raid shows, the party hides, each group in its column.
env.raidRoster = {}
for i = 1, 12 do env.raidRoster[i] = "raid" .. i end
env.groupInRaid = true
env.RefreshStateDrivers()
assert(not raid.hidden and party.hidden)
assert(shownCells(raidHeaders[1]) == "raid1,raid2,raid3,raid4,raid5")
assert(shownCells(raidHeaders[3]) == "raid11,raid12" and shownCells(raidHeaders[4]) == "")
-- Someone joins group 3 in combat.
state.combat = true
env.raidRoster[13] = "raid13"
raidHeaders[3]:Update()
assert(shownCells(raidHeaders[3]) == "raid11,raid12,raid13" and raidHeaders[3].cells[3].events.UNIT_HEALTH == "raid13")
state.combat = false

-- Healers only: a priest healer keeps the power bar; a warrior gives its
-- strip to health. With no role, mana users count.
env.UnitGroupRolesAssigned = function(unit) return unit == "raid2" and "HEALER" or unit == "raid3" and "TANK" or "NONE" end
env.UnitPowerType = function(unit) return unit == "raid4" and 1 or 0, "MANA" end
local function powerShown(each)
    engine.UnitFrame:UpdatePower(each)
    return each.power.hidden ~= true
end
local cells = raidHeaders[1].cells
assert(powerShown(cells[2]) and not powerShown(cells[3]), "healer yes, tank no")
assert(powerShown(cells[1]) and not powerShown(cells[4]), "no role: mana yes, rage no")
-- One pixel edge under a full-height health bar; edge, power (3) and edge under the other.
local edge = cells[3].health.points[2][5]
assert(edge > 0 and edge <= 1 and math.abs(cells[2].health.points[2][5] - (2 * edge + 3)) < 0.001)
assert(cells[3].events.PLAYER_ROLES_ASSIGNED, "roles decide it")
-- A role change in combat moves the bars (plain bars, not protected).
state.combat = true
env.UnitGroupRolesAssigned = function() return "HEALER" end
cells[3].scripts.OnEvent(cells[3], "PLAYER_ROLES_ASSIGNED")
assert(not cells[3].power.hidden and math.abs(cells[3].health.points[2][5] - (2 * edge + 3)) < 0.001)
state.combat = false
set("units.raid.powerFilter", "all")
assert(powerShown(cells[4]))
set("units.raid.powerFilter", "healers")

-- Range: members out of range fade to 45 %, by the client's event.
assert(cells[2].events.UNIT_IN_RANGE_UPDATE == "raid2")
env.UnitInRange = function(unit) return unit ~= "raid2", true end
cells[2].scripts.OnEvent(cells[2], "UNIT_IN_RANGE_UPDATE", "raid2")
assert(math.abs(cells[2].alpha - 0.45) < 0.001)
env.UnitInRange = function() return true, true end
cells[2].scripts.OnEvent(cells[2], "UNIT_IN_RANGE_UPDATE", "raid2")
assert(cells[2].alpha == 1)

-- Left to the layout: rows in Classic and Modern, clear of their boss row; a
-- choice made by hand holds there too.
assert(frames.db.units.raid.arrangement == "auto")
for _, name in ipairs({ "classic", "modern" }) do
    assert(engine.Layout:ApplyLayout(name))
    assert(raidHeaders[2].attributes.point == "LEFT" and raidHeaders[2].points[1][4] == 0, name .. ": rows")
    assert(raidEntry.spec.size() < 600 - 22, name .. ": the raid ends before the boss row")
    set("units.raid.arrangement", "columns")
    assert(raidHeaders[2].attributes.point == "TOP", name .. ": columns by choice")
    set("units.raid.arrangement", "auto")
end
assert(engine.Layout:ApplyLayout("aurochs"))
assert(raidHeaders[2].attributes.point == "TOP" and raidHeaders[2].points[1][4] == 106, "columns in Aurochs")

-- Each group a column instead: groups side by side.
set("units.raid.arrangement", "columns")
local ra = raidHeaders[2].attributes
assert(ra.point == "TOP" and ra.yOffset == -2 and raidHeaders[2].points[1][4] == 106 and raidHeaders[2].points[1][5] == 0)
width, height = raidEntry.spec.size()
assert(width == 8 * 104 + 7 * 2 and height == 5 * 40 + 4 * 2)
-- Auras below the cells: each step leaves room for their row.
set("units.raid.auraPlacement", "below")
assert(ra.yOffset == -(2 + 15), tostring(ra.yOffset))
set("units.raid.auraPlacement", "inside")
set("units.raid.arrangement", "rows")

-- Sorted as one list: header 1 takes all eight groups (40 buttons, made
-- now, out of combat); the others stop.
set("units.raid.sort", "role")
local first = raidHeaders[1]
assert(#first.cells == 40 and first.attributes.groupFilter == "1,2,3,4,5,6,7,8")
assert(first.attributes.groupBy == "ASSIGNEDROLE" and first.attributes.unitsPerColumn == 5 and first.attributes.maxColumns == 8)
assert(first.attributes.columnAnchorPoint == "TOP" and first.attributes.columnSpacing == 2)
assert(shownCells(first) == "raid1,raid2,raid3,raid4,raid5,raid6,raid7,raid8,raid9,raid10,raid11,raid12,raid13")
for i = 2, 8 do
    assert(raidHeaders[i].hidden and not engine.UnitFrame:IsActive(raidHeaders[i].cells[1]))
end
assert(engine.UnitFrame:IsActive(first.cells[40]))
set("units.raid.sort", "name")
assert(first.attributes.sortMethod == "NAME" and first.attributes.groupBy == nil)
-- Back to groups together: header 1 is group 1 again; its other 35 buttons rest.
set("units.raid.sort", "group")
assert(first.attributes.groupFilter == "1" and first.attributes.maxColumns == 1)
assert(not engine.UnitFrame:IsActive(first.cells[6]) and not engine.ClickFrames:IsRegistered(first.cells[6]))
assert(not raidHeaders[2].hidden and engine.UnitFrame:IsActive(raidHeaders[2].cells[1]))
assert(shownCells(raidHeaders[3]) == "raid11,raid12,raid13")

-- The preview: forty sample members in the rows.
assert(engine.Layout:SetUnlocked(true))
local raidPreview = frames.grids.raid.preview
assert(raidPreview and #raidPreview.cells == 40 and not raidPreview.hidden)
assert(raidPreview.cells[7].points[1][4] == 106 and raidPreview.cells[7].points[1][5] == -42)
-- ENG-97: the preview size shows the first 10 or 20 sample members.
set("units.raid.previewSize", "20")
assert(not raidPreview.cells[20].hidden and raidPreview.cells[21].hidden)
set("units.raid.previewSize", "10")
assert(not raidPreview.cells[10].hidden and raidPreview.cells[11].hidden)
set("units.raid.previewSize", "40")
assert(not raidPreview.cells[40].hidden)
assert(engine.Layout:SetUnlocked(false))

-- Raid frames as Blizzard's.
set("units.raid.display", "blizzard")
assert(raid.hidden and env.CompactRaidFrameContainer:GetParent() == env.UIParent)
set("units.raid.display", "auro")
assert(not raid.hidden and env.CompactRaidFrameContainer:GetParent() == hidden)

-- The main tank list: a row of raid cells above the raid, on its own spot or docked to it -----------

local tanks, tankHeader = env.AuroFramesMainTank, env.AuroFramesMainTankHeader
assert(tanks and tankHeader and tankHeader:GetParent() == tanks and #tankHeader.cells == 5)
local ta = tankHeader.attributes
assert(ta.groupFilter == "MAINTANK,MAINASSIST" and ta.showRaid == true and ta.showParty == false)
assert(ta.point == "LEFT" and ta.xOffset == 2 and ta.unitsPerColumn == 5 and ta.maxColumns == 1)
assert(tanks.drivers.visibility == "[group:raid] show; hide" and not tanks.hidden)
-- Aurochs: its own spot above the raid, with its own mover.
assert(tanks.points[1][1] == "TOPLEFT" and tanks.points[1][2] == env.UIParent and tanks.points[1][3] == "LEFT"
    and tanks.points[1][4] == 0 and tanks.points[1][5] == 329.5)
local tdb = frames.db.units.maintank
assert(tdb.width == 104 and tdb.height == 40 and tdb.auraPlacement == "inside" and not tdb.dock and tdb.growth == "right")
assert(tankHeader.cells[1].width == 104)
local tankEntry = engine.Layout:GetEntry("AuroFrames:maintank")
assert(tankEntry and tankEntry.spec.isActive())
-- Docked: 8 above the raid, moving with it, no mover of its own.
set("units.maintank.dock", true)
assert(tanks.points[1][1] == "BOTTOMLEFT" and tanks.points[1][2] == raid and tanks.points[1][3] == "TOPLEFT"
    and tanks.points[1][4] == 0 and tanks.points[1][5] == 8)
assert(not tankEntry.spec.isActive(), "docked: it moves with the raid, no mover of its own")
-- The client lists the main tanks and assists, in combat too.
env.mainTanks = { "raid3", "raid7" }
state.combat = true
tankHeader:Update()
assert(shownCells(tankHeader) == "raid3,raid7" and tankHeader.cells[2].events.UNIT_HEALTH == "raid7")
state.combat = false
set("units.maintank.dockGap", 12)
assert(tanks.points[1][5] == 12)
-- Undocked: its own spot, and its own mover.
set("units.maintank.dock", false)
assert(tanks.points[1][1] == "TOPLEFT" and tanks.points[1][2] == env.UIParent and tanks.points[1][5] == 329.5)
assert(tankEntry.spec.isActive())
set("units.maintank.dock", true)
-- Docked, but the raid is Blizzard's: its own spot until the raid is AuroUI's again.
set("units.raid.display", "blizzard")
assert(tanks.points[1][5] == 329.5 and tankEntry.spec.isActive() and not tanks.hidden)
set("units.raid.display", "auro")
assert(tanks.points[1][2] == raid and tanks.points[1][5] == 12)
set("units.maintank.dockGap", 8)
-- Hidden: only AuroUI's list goes; Blizzard's raid frames are the raid's.
set("units.maintank.display", "hidden")
assert(tanks.hidden and env.CompactRaidFrameContainer:GetParent() == hidden)
set("units.maintank.display", "auro")
assert(not tanks.hidden)

-- Raid pets: a band after the grid -----------------------------------------------------------------

assert(not env.AuroFramesRaidPetHeader, "pets are off by default")
set("units.raid.showPets", true)
local raidPets = env.AuroFramesRaidPetHeader
assert(raidPets and raidPets.template == "SecureGroupPetHeaderTemplate" and raidPets:GetParent() == raid)
assert(#raidPets.cells == 40 and raidPets.cells[1].width == 104 and raidPets.cells[1].height == 20)
local pa = raidPets.attributes
assert(pa.point == "LEFT" and pa.xOffset == 2 and pa.unitsPerColumn == 5 and pa.maxColumns == 8)
assert(pa.columnAnchorPoint == "TOP" and pa.groupFilter == "1,2,3,4,5,6,7,8" and pa.showRaid == true)
assert(raidPets.points[1][1] == "TOPLEFT" and raidPets.points[1][2] == raid and raidPets.points[1][3] == "BOTTOMLEFT"
    and raidPets.points[1][5] == -2)
env.raidPets = { "raidpet2", "raidpet5" }
raidPets:Update()
assert(shownCells(raidPets) == "raidpet2,raidpet5")
-- Pet cells: name, health and two debuffs inside; no power bar, no icons.
local petCell = raidPets.cells[1]
assert(engine.UnitFrame:Option(petCell, "powerHeight") == 0 and petCell.power.hidden)
assert(engine.UnitFrame:Option(petCell, "debuffCount") == 2 and engine.UnitFrame:Option(petCell, "buffCount") == 0)
assert(engine.UnitFrame:Option(petCell, "showRoleIcon") == false and engine.UnitFrame:Option(petCell, "privateAuras") == 0)
assert(engine.UnitFrame:Option(petCell, "textSize") == 10)
-- Each group a column: the band goes to the right.
set("units.raid.arrangement", "columns")
assert(raidPets.points[1][3] == "TOPRIGHT" and raidPets.points[1][4] == 2 and pa.point == "TOP")
set("units.raid.arrangement", "rows")
set("units.raid.showPets", false)
assert(raidPets.hidden and not engine.UnitFrame:IsActive(raidPets.cells[1]))
assert(not engine.ClickFrames:IsRegistered(raidPets.cells[1]))

-- A login or /reload inside a raid: the headers are made with members already
-- there. Each cell keeps one anchor, the row's; a second one from before the
-- settings were in ran the rows down like a staircase. The same after the
-- arrangement changes.
local function onlyAnchor(headers, point)
    for index, rowHeader in pairs(headers) do
        -- Stopped headers (the pets, off now) keep what they had until used again.
        for i, raidCell in ipairs(rowHeader.used and rowHeader.cells or {}) do
            local points = raidCell.points or {}
            if raidCell.hidden then
                assert(#points == 0, "a spare cell has no anchor")
            else
                assert(#points == 1 and points[1][1] == point, "header " .. tostring(index) .. " cell " .. i .. ": "
                    .. #points .. " anchors")
            end
        end
    end
end
set("units.raid.arrangement", "columns")
onlyAnchor(frames.grids.raid.headers, "TOP")
set("units.raid.arrangement", "rows")
onlyAnchor(frames.grids.raid.headers, "LEFT")
local before = frames.grids.raid.headers
frames.grids.raid.headers = {}
frames:ApplyGroups(frames.db, true)
local remade = frames.grids.raid.headers
assert(remade[1] ~= before[1] and shownCells(remade[1]) == "raid1,raid2,raid3,raid4,raid5", "made again in the raid")
onlyAnchor(remade, "LEFT")
frames.grids.raid.headers = before
frames:ApplyGroups(frames.db, true)

-- Leaving the raid.
env.groupInRaid = nil
env.RefreshStateDrivers()
assert(raid.hidden and not party.hidden and tanks.hidden)

-- Party pets: a column beside the party, each one owner's step down ---------------------------------

set("units.party.showPets", true)
local partyPets = env.AuroFramesPartyPetHeader
assert(partyPets and partyPets:GetParent() == party and #partyPets.cells == 5)
assert(partyPets.cells[1].width == 84 and partyPets.cells[1].height == 24, "60 % of a party cell")
local qa = partyPets.attributes
assert(qa.point == "TOP" and qa.yOffset == -(40 + 36 - 24) and qa.showParty == true and qa.showPlayer == true)
assert(partyPets.points[1][1] == "TOPLEFT" and partyPets.points[1][3] == "TOPRIGHT" and partyPets.points[1][4] == 2)
env.groupPets = { "pet", "partypet1" }
partyPets:Update()
assert(shownCells(partyPets) == "pet,partypet1")
-- In a row: pets below it, as wide as a cell.
set("units.party.growth", "right")
assert(partyPets.cells[1].width == 140 and partyPets.cells[1].height == 20)
assert(partyPets.points[1][3] == "BOTTOMLEFT" and partyPets.points[1][5] == -36 and qa.xOffset == 2)
set("units.party.growth", "down")
set("units.party.showPets", false)
assert(partyPets.hidden)

-- Bosses: five watched frames in a centred line ----------------------------------------------------

local bossBox = env.AuroFramesBoss
assert(bossBox and not bossBox.hidden and bossBox.points[1][1] == "TOP" and bossBox.points[1][3] == "TOP"
    and bossBox.points[1][4] == 0 and bossBox.points[1][5] == -122)
-- Classic and Modern: under Blizzard's breath timers and clear of the raid
-- (both show in a raid boss fight); then back to Aurochs.
for _, name in ipairs({ "classic", "modern" }) do
    assert(engine.Layout:ApplyLayout(name) and bossBox.points[1][5] == -184, name .. ": under the timers")
    local raidBox = env.AuroFramesRaid
    assert(bossBox.points[1][1] == "TOPLEFT" and raidBox.points[1][1] == "TOPLEFT"
        and bossBox.points[1][4] >= raidBox.points[1][4] + raidBox.width + 20, name .. ": right of the raid")
    assert(env.AuroFramesMirrorTimers == nil or env.AuroFramesMirrorTimers.points[1][5] == -118)
end
assert(engine.Layout:ApplyLayout("aurochs") and bossBox.points[1][5] == -122)
assert(env.Boss1TargetFrame:GetParent() == hidden and env.BossTargetFrameContainer:GetParent() == hidden)
local bdb = frames.db.units.boss
assert(bdb.width == 160 and bdb.height == 26 and bdb.powerHeight == 3 and bdb.showPortrait and bdb.align == "center")
assert(bdb.tooltip == "always" and bdb.growth == "right" and bdb.spacing == 20 and not bdb.highlightAggro
    and bdb.privateAuras == 0)
-- Aurochs: a row at the top centre, 20 apart, each cast bar above its boss.
assert(env.AuroFramesBoss1.castBar.points[1][1] == "BOTTOM" and env.AuroFramesBoss1.castBar.points[1][3] == "TOP")
-- Blizzard's column, 4 apart, for the checks below: cast bars to the left.
set("units.boss.growth", "down")
set("units.boss.spacing", 4)
local boss = {}
for i = 1, 5 do
    boss[i] = env["AuroFramesBoss" .. i]
    assert(boss[i] and boss[i]:GetParent() == bossBox and boss[i].unit == "boss" .. i and boss[i].watched)
    assert(boss[i].width == 160 and engine.ClickFrames:IsRegistered(boss[i]))
    local bar = boss[i].castBar
    assert(bar.points[1][1] == "RIGHT" and bar.points[1][2] == boss[i] and bar.points[1][3] == "LEFT"
        and bar.points[1][4] == -4 and bar.width == 160)
    assert(engine.CastBar:IsEnabled(bar), "cast bars on by default")
end
assert(engine.UnitFrame:Option(boss[1], "portraitSide") == "RIGHT")
-- One step: 26 high, 4 spacing and one aura row (3 + 3 at 12: 13).
local STEP = 26 + 4 + 13
local bossEntry = engine.Layout:GetEntry("AuroFrames:boss")
width, height = bossEntry.spec.size()
assert(width == 160 and height == 5 * 26 + 4 * (4 + 13), height)
-- No boss up: the line's start.
assert(boss[1].points[1][1] == "TOPLEFT" and boss[1].points[1][5] == 0 and boss[2].points[1][5] == -STEP)

-- Secure snippets run here, so a state handler lines them up in combat.
local handler = frames.grids.boss.handler
assert(handler and handler:GetParent() == bossBox and handler.drivers.bosscount:find("@boss5,exists", 1, true))
assert(handler:GetFrameRef("boss3") == boss[3] and handler.attributes.corner == "TOPLEFT")
-- Two bosses appear in combat: centred, one and a half and two and a half steps down.
state.combat = true
bosses.boss1, bosses.boss2 = true, true
runState(handler, "bosscount", "2")
assert(boss[1].points[1][2] == "$parent" and boss[1].points[1][5] == -1.5 * STEP and boss[2].points[1][5] == -2.5 * STEP)
state.combat = false
-- Out of combat the same, from the client's units.
engine.events.scripts.OnEvent(engine.events, "PLAYER_REGEN_ENABLED")
frames:PlaceBosses(frames.grids.boss, frames.groups[4], frames.db)
assert(boss[1].points[1][2] == bossBox and boss[1].points[1][5] == -1.5 * STEP)
-- The other lines.
set("units.boss.align", "start")
assert(boss[1].points[1][5] == 0 and handler.attributes["y-2-2"] == -STEP)
set("units.boss.align", "end")
assert(boss[1].points[1][5] == -3 * STEP and boss[2].points[1][5] == -4 * STEP)
set("units.boss.align", "spread")
assert(boss[1].points[1][5] == 0 and boss[2].points[1][5] == -4 * STEP and handler.attributes["y-1-1"] == -2 * STEP)
set("units.boss.align", "center")
-- A row: the same slots across.
set("units.boss.growth", "right")
assert(boss[1].points[1][4] == 1.5 * (160 + 4) and boss[1].points[1][5] == 0)
set("units.boss.growth", "down")
-- Without snippets (a client that refuses them) they keep the slots set out of combat.
frames.grids.boss.handler = false
frames:PlaceBosses(frames.grids.boss, frames.groups[4], frames.db)
assert(boss[1].points[1][5] == -1.5 * STEP)
frames.grids.boss.handler = handler
bosses.boss1, bosses.boss2 = nil, nil

-- The preview: three sample bosses, so the alignment shows.
assert(engine.Layout:SetUnlocked(true))
local bossPreview = frames.grids.boss.preview
assert(bossPreview and #bossPreview.cells == 3 and bossPreview.cells[1].points[1][5] == -STEP)
assert(bossPreview.cells[1].text.text == "Boss 1")
assert(engine.Layout:SetUnlocked(false))

-- Cast bars: the module's switch and the bosses' own.
set("units.boss.showCast", false)
assert(not engine.CastBar:IsEnabled(boss[1].castBar))
set("units.boss.showCast", true)
set("showCastBars", false)
assert(not engine.CastBar:IsEnabled(boss[2].castBar))
set("showCastBars", true)

-- Blizzard's bosses.
set("units.boss.display", "blizzard")
assert(bossBox.hidden and not engine.UnitFrame:IsActive(boss[1]) and not boss[1].watched)
assert(not engine.CastBar:IsEnabled(boss[1].castBar) and env.Boss1TargetFrame:GetParent() == env.UIParent)
assert(handler.drivers.bosscount == nil, "no handler left running")
set("units.boss.display", "auro")
assert(not bossBox.hidden and boss[1].watched and env.Boss1TargetFrame:GetParent() == hidden)

-- Flag carriers: shown in a battleground only, in Blizzard's place under the minimap ----------------

local flagBox, flag = env.AuroFramesFlag, {}
assert(flagBox and flagBox.hidden, "hidden outside a battleground")
assert(flagBox.points[1][1] == "TOPRIGHT" and flagBox.points[1][4] == -4 and flagBox.points[1][5] == -262)
assert(env.ArenaEnemyFramesContainer:GetParent() == hidden, "Blizzard's are replaced")
for i = 1, 5 do
    flag[i] = env["AuroFramesFlag" .. i]
    assert(flag[i].unit == "arena" .. i and flag[i].watched and engine.ClickFrames:IsRegistered(flag[i]))
    assert(flag[i].points[1][1] == "TOPLEFT" and flag[i].points[1][5] == -(i - 1) * (34 + 4 + 13), "a column")
end
assert(not frames.grids.flag.handler, "always from the start: nothing to line up")
local flagWatcher = client.find(created, function(widget)
    return widget.events and widget.events.ARENA_OPPONENT_UPDATE
end)
assert(flagWatcher, "the flag carrier watcher")
local function fireFlag(event, ...) flagWatcher.scripts.OnEvent(flagWatcher, event, ...) end
-- Arenas use the same units for opponents, on Blizzard's other frames.
place = "arena"
fireFlag("PLAYER_ENTERING_WORLD")
assert(flagBox.hidden, "not in an arena")
-- A battleground entered in combat: the secure frames wait.
place, state.combat = "pvp", true
fireFlag("PLAYER_ENTERING_WORLD")
assert(flagBox.hidden)
afterCombat()
assert(not flagBox.hidden)
-- Taken, in combat: the name and the carrier's side.
state.combat = true
carriers.arena1 = { name = "Syco", side = "Alliance", seen = true }
fireFlag("ARENA_OPPONENT_UPDATE", "arena1", "seen")
assert(flag[1].sideIcon.texture:find("Alliance$") and not flag[1].sideIcon.hidden and flag[1].note.hidden)
-- Out of sight: a grey note in its place, also in combat; then seen, then dropped.
carriers.arena1.seen = false
flag[1].scripts.OnHide(flag[1])
assert(not flag[1].note.hidden and flag[1].note.name.text == "arena1" and flag[1].note.status.text == "Out of sight")
carriers.arena1.seen = true
fireFlag("ARENA_OPPONENT_UPDATE", "arena1", "seen")
assert(flag[1].note.hidden)
carriers.arena1.seen = false
fireFlag("ARENA_OPPONENT_UPDATE", "arena1", "unseen")
assert(not flag[1].note.hidden)
carriers.arena1 = nil
fireFlag("ARENA_OPPONENT_UPDATE", "arena1", "cleared")
assert(flag[1].note.hidden and flag[2].note.hidden)
afterCombat()
-- Blizzard's instead, and back.
set("units.flag.display", "blizzard")
assert(flagBox.hidden and not flag[1].watched and env.ArenaEnemyFramesContainer:GetParent() == env.UIParent)
fireFlag("PLAYER_ENTERING_WORLD")
assert(flagBox.hidden)
set("units.flag.display", "auro")
assert(not flagBox.hidden and env.ArenaEnemyFramesContainer:GetParent() == hidden)
place = "none"
fireFlag("PLAYER_ENTERING_WORLD")
assert(flagBox.hidden)

-- Repair ------------------------------------------------------------------------------------------

local saved = frames.db
saved.units.party.growth, saved.units.party.spacing, saved.units.party.sort = "sideways", 99, 3
saved.units.party.privateAuras, saved.units.party.showSolo = 9, "yes"
local fixed = frames:Repair(saved)
assert(saved.units.party.growth == "down" and saved.units.party.spacing == 2 and saved.units.party.sort == "index")
assert(saved.units.party.privateAuras == 2 and saved.units.party.showSolo == false and #fixed == 5)
saved.units.raid.arrangement, saved.units.raid.sort, saved.units.raid.powerFilter = "diagonal", "class", "tanks"
saved.units.raid.rangeAlpha = 120
fixed = frames:Repair(saved)
assert(saved.units.raid.arrangement == "auto" and saved.units.raid.sort == "group")
assert(saved.units.raid.powerFilter == "healers" and saved.units.raid.rangeAlpha == 45 and #fixed == 4)
-- The party keeps its own sorts ("group" is the raid's).
saved.units.party.sort = "group"
frames:Repair(saved)
assert(saved.units.party.sort == "index")
-- The solo frames have no group settings to repair.
assert(saved.units.player.growth == nil and saved.units.player.spacing == nil and saved.units.player.rangeAlpha == nil)
assert(saved.units.raid.growth == nil and saved.units.party.arrangement == nil)
saved.units.boss.align, saved.units.boss.showCast = "middle", 1
fixed = frames:Repair(saved)
assert(saved.units.boss.align == "center" and saved.units.boss.showCast == true and #fixed == 2)
saved.units.raid.minTextSize, saved.units.raid.fitText, saved.units.raid.dispelBadge = 30, "x", 1
fixed = frames:Repair(saved)
assert(saved.units.raid.minTextSize == 10 and saved.units.raid.fitText == true and saved.units.raid.dispelBadge == false)
assert(#fixed == 3)

-- Settings page: the party is one of the frames to edit -------------------------------------------

local module
for _, each in ipairs(engine:GetModules()) do
    if each.name == "AuroFrames" then module = each end
end
local labels = {}
for _, setting in ipairs(module.options.settings) do
    if setting.key and setting.key:find("^units%.party%.") then labels[#labels + 1] = setting.label end
end
local list = table.concat(labels, "|")
for _, label in ipairs({ "Grow toward", "Spacing", "Sort", "Include yourself", "Show while solo", "Aura icons",
    "Private auras", "Target border", "Power bars", "Out of range opacity", "Pets" }) do
    assert(list:find(label, 1, true), label)
end
assert(not list:find("Quest boss", 1, true) and not list:find("Raid group", 1, true) and not list:find("Arrange", 1, true))
labels = {}
for _, setting in ipairs(module.options.settings) do
    if setting.key and setting.key:find("^units%.raid%.") then
        labels[#labels + 1] = setting.label
        if setting.key == "units.raid.sort" then assert(setting.choices == frames.raidSorts) end
    end
end
list = table.concat(labels, "|")
assert(list:find("Arrange", 1, true) and not list:find("Grow toward", 1, true) and not list:find("Include yourself", 1, true))
assert(list:find("Pets", 1, true) and not list:find("Dock above the raid", 1, true))
labels = {}
for _, setting in ipairs(module.options.settings) do
    if setting.key and setting.key:find("^units%.maintank%.") then labels[#labels + 1] = setting.label end
end
list = table.concat(labels, "|")
assert(list:find("Dock above the raid", 1, true) and list:find("Gap above the raid", 1, true) and not list:find("Pets", 1, true))
labels = {}
for _, setting in ipairs(module.options.settings) do
    if setting.key and setting.key:find("^units%.boss%.") then labels[#labels + 1] = setting.label end
end
list = table.concat(labels, "|")
assert(list:find("Line up", 1, true) and list:find("Boss cast bars", 1, true))
assert(not list:find("Sort", 1, true) and not list:find("Power bars", 1, true) and not list:find("Out of range", 1, true))

-- Group fading (M5f) -----------------------------------------------------------------------------

-- Nothing needs the frames: no target, out of combat.
local exists = env.UnitExists
env.UnitExists = function(unit)
    if unit == "target" then return false end
    return exists(unit)
end
local partyCell, raidCell = header.cells[1], frames.grids.raid.headers[1].cells[1]
local tankCell = frames.grids.maintank.headers[1].cells[1]
assert(partyCell.auro.baseAlpha == nil and not frames.db.fader.groups, "off by default")
set("fader.groups", true)
assert(partyCell.auro.baseAlpha == 0.3 and raidCell.auro.baseAlpha == 0.3 and tankCell.auro.baseAlpha == 0.3)
assert(frames.created.player.auro.baseAlpha == nil, "the solo frames have their own switch")
-- Hovering one cell brings its whole grid back, not the others.
partyCell:Show()
partyCell.mouseOver = true
partyCell.scripts.OnEnter(partyCell)
assert(partyCell.auro.baseAlpha == nil and header.cells[2].auro.baseAlpha == nil and raidCell.auro.baseAlpha == 0.3)
partyCell.mouseOver = false
partyCell.scripts.OnLeave(partyCell)
assert(header.cells[2].auro.baseAlpha == 0.3)
-- In combat, or with a target, everything comes back.
state.combat = true
frames:UpdateFader()
assert(partyCell.auro.baseAlpha == nil and raidCell.auro.baseAlpha == nil)
state.combat = false
frames:UpdateFader()
assert(raidCell.auro.baseAlpha == 0.3)
env.UnitExists = exists
frames:UpdateFader()
assert(raidCell.auro.baseAlpha == nil, "a target")
env.UnitExists = function(unit)
    if unit == "target" then return false end
    return exists(unit)
end
set("fader.alpha", 50)
assert(raidCell.auro.baseAlpha == 0.5)
set("fader.groups", false)
assert(raidCell.auro.baseAlpha == nil and partyCell.auro.baseAlpha == nil)
env.UnitExists = exists

-- Off: everything back ----------------------------------------------------------------------------

assert(engine:SetModuleEnabled("AuroFrames", false))
assert(party.hidden and raid.hidden and tanks.hidden and bossBox.hidden and not engine.UnitFrame:IsActive(header.cells[1]))
assert(env.Boss1TargetFrame:GetParent() == env.UIParent)
assert(env.CompactRaidFrameContainer:GetParent() == env.UIParent)
assert(env.PartyFrame:GetParent() == env.UIParent and env.CompactPartyFrame:GetParent() == env.UIParent)
assert(engine:SetModuleEnabled("AuroFrames", true))
assert(not party.hidden and #header.cells == 5, "the same buttons again; frames cannot be destroyed")

assert(#state.errors == 0, tostring(state.errors[1]))
print("AuroFrames: party, raid and main tank frames on secure group headers, adopted buttons, members in combat, "
    .. "sorting, groups as rows or columns, growth, spacing for aura rows, healers-only power, range fading, docking, "
    .. "party and raid pets, boss frames with side cast bars and an aligned line, group fading, frame types, "
    .. "capabilities, layout, preview, repair and combat passed")

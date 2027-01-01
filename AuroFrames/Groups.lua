-- AuroFrames' group grids (M5e): the party, the raid, the main tank list,
-- their pets, the boss frames (Bosses.lua) and the flag carriers (FlagCarriers.lua). Blizzard's secure group header fills, sorts, shows
-- and hides the cells, in combat too. Every button is made out of combat when
-- a header is first set up, and the engine builder adopts each one, so
-- nothing is created in combat. AuroUI never calls a header's update: a
-- change sets an attribute, and the header runs its own update in secure code.
--
-- Each grid is a plain container at the saved spot, with the visibility
-- driver; its headers sit inside it. The party has one header. The raid has
-- one per raid group while groups stay together (each a row or column), or
-- one for all 40 when sorted another way. The main tank list docks above the
-- raid. Pets have a pet header of their own, beside the party or in a band
-- after the raid.
local _, frames = ...
local engine = AuroEngine
local UnitFrame = engine.UnitFrame

frames.groupGrowths = {
    { value = "down", label = "Down" },
    { value = "up", label = "Up" },
    { value = "right", label = "Right" },
    { value = "left", label = "Left" },
}
frames.groupSorts = {
    { value = "index", label = "Group order" },
    { value = "role", label = "By role" },
    { value = "name", label = "By name" },
}
frames.raidSorts = {
    { value = "group", label = "Groups together" },
    { value = "index", label = "Raid order" },
    { value = "role", label = "By role" },
    { value = "name", label = "By name" },
}
-- auto: columns, which keep a small raid narrow; rows in Classic and Modern,
-- whose boss row starts beside five cells (columns from group 6 on cover it).
frames.raidArrangements = {
    { value = "auto", label = "Match the layout" },
    { value = "rows", label = "Each group a row" },
    { value = "columns", label = "Each group a column" },
}
-- ENG-97: how many sample members the raid preview shows.
frames.raidPreviewSizes = {
    { value = "10", label = "10 players" },
    { value = "20", label = "20 players" },
    { value = "40", label = "40 players" },
}
frames.bossAligns = {
    { value = "start", label = "Start" },
    { value = "center", label = "Centre" },
    { value = "end", label = "End" },
    { value = "spread", label = "Spread" },
}
frames.auraPlacements = {
    { value = "below", label = "Below the frame" },
    { value = "inside", label = "Inside the health bar" },
}

-- Spots, sizes and defaults. unit: the settings key (db.units,
-- db.positions). kind: party or raid units. count: the most members. groups
-- and groupSize: raid groups. filter: the header's groupFilter. pets: a pet
-- header can follow. dock: the grid this one can dock to. cell: settings only
-- this grid has, or whose default differs from the other cells'. choices:
-- its own lists for repair and the settings page.
frames.groups = {
    { unit = "party", name = "Party", label = "Party", kind = "party", capability = "partyFrames", cleaner = "party",
      count = 5, pets = true,
      width = 140, height = 40, powerHeight = 4, textSize = 11, marker = "RIGHT", portrait = "LEFT",
      -- The raid grid takes over in a raid.
      visibility = "[group:raid] hide; show",
      position = { point = "TOPLEFT", relPoint = "LEFT", x = 4, y = 269 },
      -- Everyone's buffs (6 at 16) and debuffs below, as Blizzard's party.
      cell = { growth = "down", sort = "index", showPlayer = true, showSolo = false, powerFilter = "all",
          buffCount = 6, debuffCount = 3, auraSize = 16, auraPlacement = "below", onlyMyBuffs = false,
          showPets = false,
          -- The name on its own line above the health numbers, and smaller before it is cut.
          twoLineText = true, minTextSize = 8, healthFormat = "currentMax" },
      choices = { growth = frames.groupGrowths, sort = frames.groupSorts } },
    { unit = "raid", name = "Raid", label = "Raid", kind = "raid", capability = "raidFrames", cleaner = "raid",
      count = 40, groups = 8, groupSize = 5, pets = true,
      width = 104, height = 40, powerHeight = 3, textSize = 12, marker = "TOP", portrait = "LEFT",
      visibility = "[group:raid] show; hide",
      position = { point = "TOPLEFT", relPoint = "LEFT", x = 4, y = 205 },
      -- Compact cells, as Blizzard's raid frames: your own buffs (heals over
      -- time stand out) and the debuffs inside the health bar; power for
      -- healers only. Each group a column of five (auto, in Aurochs): a
      -- battleground of ten takes two cells of width, not five.
      cell = { arrangement = "auto", sort = "group", powerFilter = "healers",
          buffCount = 3, debuffCount = 3, auraSize = 14, auraPlacement = "inside", onlyMyBuffs = true, shortBuffs = true,
          showPets = false, previewSize = "40" },
      choices = { arrangement = frames.raidArrangements, sort = frames.raidSorts,
          previewSize = frames.raidPreviewSizes } },
    -- Main tanks and main assists, as Blizzard's raid frames list them, in a
    -- raid only: raid cells in a row above the raid grid, on their own (Aurochs).
    { unit = "maintank", name = "MainTank", label = "Main tanks", kind = "raid", capability = "raidFrames",
      count = 5, filter = "MAINTANK,MAINASSIST", dock = "raid",
      width = 104, height = 40, powerHeight = 3, textSize = 12, marker = "TOP", portrait = "LEFT",
      visibility = "[group:raid] show; hide",
      position = { point = "TOPLEFT", relPoint = "LEFT", x = 0, y = 329.5 },
      cell = { growth = "right", sort = "index", powerFilter = "healers", dock = false, dockGap = 8,
          buffCount = 3, debuffCount = 3, auraSize = 14, auraPlacement = "inside", onlyMyBuffs = true, shortBuffs = true },
      choices = { growth = frames.groupGrowths, sort = frames.groupSorts } },
    -- Bosses in a row at the top centre, centred in room for five, 20 apart
    -- (Aurochs), under the navigation arrow. No header (their units are fixed); no capability (no group
    -- addon claims them).
    { unit = "boss", name = "Boss", label = "Bosses", sample = "Boss", kind = "boss", cleaner = "boss", count = 5,
      previewCount = 3,
      width = 160, height = 26, powerHeight = 3, textSize = 11, marker = "TOP", portrait = "RIGHT",
      position = { point = "TOP", relPoint = "TOP", x = 0, y = -122 },
      cell = { growth = "right", align = "center", showCast = true, spacing = 20, showPortrait = true,
          tooltip = "always", powerFilter = "all", rangeAlpha = 100, buffCount = 3, debuffCount = 3, auraSize = 12,
          auraPlacement = "below", onlyMyBuffs = false, highlightAggro = false, highlightMouseover = false,
          dispelHighlight = false, privateAuras = 0, showRoleIcon = false, showStateIcons = false },
      choices = { growth = frames.groupGrowths, align = frames.bossAligns } },
    -- Battleground flag carriers, where Blizzard's sit: a column under the
    -- minimap, its portraits at the screen's edge, ending above the bars.
    { unit = "flag", name = "Flag", label = "Flag carriers", sample = "Carrier", kind = "boss", token = "arena",
      cleaner = "flagCarriers", count = 5, previewCount = 2,
      width = 160, height = 34, powerHeight = 3, textSize = 11, marker = "LEFT", portrait = "RIGHT",
      position = { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -4, y = -262 },
      cell = { growth = "down", showCast = true, spacing = 4, showPortrait = true,
          tooltip = "always", powerFilter = "all", rangeAlpha = 100, buffCount = 3, debuffCount = 3, auraSize = 12,
          auraPlacement = "below", onlyMyBuffs = false, highlightAggro = false, highlightMouseover = false,
          dispelHighlight = false, privateAuras = 0, showRoleIcon = false, showStateIcons = false,
          twoLineText = true, minTextSize = 8, healthFormat = "currentMax" },
      choices = { growth = frames.groupGrowths } },
}
local SAMPLES = { "WARRIOR", "PRIEST", "MAGE", "ROGUE", "DRUID", "PALADIN", "HUNTER", "WARLOCK", "SHAMAN" }
for _, info in ipairs(frames.groups) do info.group = true end

-- Blizzard Classic and Modern: party and raid hang from Blizzard's raid manager
-- at the top left (the party's spot in the capture; the raid shares it, as only
-- one shows). Blizzard lists main tanks inside the raid, so AuroUI's row sits
-- under the raid, clear of the party column. Bosses were not captured (Blizzard
-- places them at runtime): their row starts just right of the raid's default
-- width (five 104-wide cells), as both show in a raid boss fight, under the
-- breath timers.
for _, name in ipairs({ "classic", "modern" }) do
    local spots = frames.layouts[name]
    spots.party = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 22, y = -147 }
    spots.raid = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 22, y = -147 }
    spots.maintank = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 170, y = -489 }
    spots.boss = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 600, y = -184 }
    spots.flag = { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -4, y = -262 }
end

-- The header's point for each party growth, the direction of each step, and
-- the container corner the header holds to.
local GROWTH = {
    down = { point = "TOP", x = 0, y = -1, corner = "TOPLEFT" },
    up = { point = "BOTTOM", x = 0, y = 1, corner = "BOTTOMLEFT" },
    right = { point = "LEFT", x = 1, y = 0, corner = "TOPLEFT" },
    left = { point = "RIGHT", x = -1, y = 0, corner = "TOPRIGHT" },
}
local ALL_GROUPS = "1,2,3,4,5,6,7,8"

local grids = {}   -- unit -> { container, headers, active, preview }
frames.grids = grids

function frames:OwnsGroup(info)
    if self.handle == nil then return false end
    return info.capability == nil or self.handle:OwnsCapability(info.capability)
end

-- Geometry ------------------------------------------------------------------------------------

local function groupsInRows(cfg)
    if cfg.arrangement == "auto" then return engine.Layout:IsBlizzard() end
    return cfg.arrangement == "rows"
end

-- The room below a cell: the spacing, its detail row and its aura rows.
local function stackGap(self, info, db)
    local cfg = frames:UnitConfig(info.unit, db)
    local shared = self:SharedFor(info, db)
    return cfg.spacing + UnitFrame:DetailHeight(cfg, shared) + UnitFrame:AuraRoom(cfg, shared)
end

-- How a grid is laid out: the container corner everything holds to, the
-- step between cells of a group (along) and between groups (across), and
-- the header attributes that give the same steps.
function frames:GridLayout(info, db)
    local cfg = frames:UnitConfig(info.unit, db)
    local w, h, spacing = cfg.width, cfg.height, cfg.spacing
    local stacked = stackGap(self, info, db)
    if info.groups then
        local rows = groupsInRows(cfg)
        return {
            corner = "TOPLEFT", perGroup = info.groupSize, groups = info.groups,
            along = rows and { w + spacing, 0 } or { 0, -(h + stacked) },
            across = rows and { 0, -(h + stacked) } or { w + spacing, 0 },
            point = rows and "LEFT" or "TOP",
            xOffset = rows and spacing or 0, yOffset = rows and 0 or -stacked,
            columnAnchorPoint = rows and "TOP" or "LEFT", columnSpacing = rows and stacked or spacing,
        }
    end
    local growth = GROWTH[cfg.growth]
    local gap = growth.y == 0 and spacing or stacked
    return {
        corner = growth.corner, perGroup = info.count, groups = 1,
        along = { growth.x * (w + gap), growth.y * (h + gap) }, across = { 0, 0 },
        point = growth.point, xOffset = growth.x * gap, yOffset = growth.y * gap,
    }
end

-- The space a full grid takes (the mover's box).
function frames:GroupSize(info, db)
    local cfg, layout = frames:UnitConfig(info.unit, db), self:GridLayout(info, db)
    return cfg.width + (layout.perGroup - 1) * math.abs(layout.along[1]) + (layout.groups - 1) * math.abs(layout.across[1]),
        cfg.height + (layout.perGroup - 1) * math.abs(layout.along[2]) + (layout.groups - 1) * math.abs(layout.across[2])
end

-- Pets ----------------------------------------------------------------------------------------
-- As Blizzard's compact pets: name, health and two debuffs
-- inside the bar, no power, icons or borders but the debuff type's. Party
-- pets stand in a column beside the party (60 % of a cell) with each pet
-- one owner's step down, so they sit beside their owners while everyone has
-- one. Below a row (and in the raid's band) they take the cell's width and
-- half its height.

local PET_OFF = { "showPortrait", "showCombatFeedback", "showRoleIcon", "showLeader", "showGroup", "showStateIcons",
    "showLevel", "showPvP", "showThreat", "showRole", "highlightTarget", "highlightAggro", "dispelBadge" }

local function petsBelow(info, cfg)
    return info.groups ~= nil or GROWTH[cfg.growth].y == 0
end

local function petConfig(info, cfg)
    local below = petsBelow(info, cfg)
    local pet = setmetatable({}, { __index = cfg })
    pet.width = below and cfg.width or math.max(40, math.floor(cfg.width * 0.6 + 0.5))
    pet.height = math.max(14, math.floor(cfg.height * (below and 0.5 or 0.6) + 0.5))
    pet.powerHeight, pet.textSize = 0, math.max(8, cfg.textSize - 2)
    pet.buffCount, pet.debuffCount, pet.auraPlacement, pet.privateAuras = 0, 2, "inside", 0
    for _, key in ipairs(PET_OFF) do pet[key] = false end
    -- One line, too short for both numbers beside the name.
    pet.twoLineText = false
    if cfg.healthFormat == "currentMax" then pet.healthFormat = "missing" end
    return pet
end
frames.PetConfig = function(_, info, cfg) return petConfig(info, cfg) end

-- Where the pet header goes (its point, the container's point and offsets)
-- and the steps between pets.
local function petLayout(self, info, db)
    local cfg = frames:UnitConfig(info.unit, db)
    local pet = petConfig(info, cfg)
    local spacing, stacked = cfg.spacing, stackGap(self, info, db)
    if info.groups then
        if groupsInRows(cfg) then
            return { anchor = { "TOPLEFT", "BOTTOMLEFT", 0, -stacked }, point = "LEFT", xOffset = spacing, yOffset = 0,
                perColumn = info.groupSize, columns = info.groups, columnAnchorPoint = "TOP", columnSpacing = spacing }
        end
        return { anchor = { "TOPLEFT", "TOPRIGHT", spacing, 0 }, point = "TOP", xOffset = 0, yOffset = -spacing,
            perColumn = info.groupSize, columns = info.groups, columnAnchorPoint = "LEFT", columnSpacing = spacing }
    end
    local growth = GROWTH[cfg.growth]
    local layout = { point = growth.point, perColumn = info.count, columns = 1 }
    if growth.y ~= 0 then
        -- One owner's step per pet: the cell, the room under it, less the pet.
        layout.xOffset, layout.yOffset = 0, growth.y * (cfg.height + stacked - pet.height)
        layout.anchor = growth.y < 0 and { "TOPLEFT", "TOPRIGHT", spacing, 0 }
            or { "BOTTOMLEFT", "BOTTOMRIGHT", spacing, 0 }
    else
        layout.xOffset, layout.yOffset = growth.x * spacing, 0
        layout.anchor = growth.x > 0 and { "TOPLEFT", "BOTTOMLEFT", 0, -stacked }
            or { "TOPRIGHT", "BOTTOMRIGHT", 0, -stacked }
    end
    return layout
end

-- The headers a grid needs now: the slot each holds, its raid groups and
-- its buttons; then the pet header when pets are on.
local function headerSpecs(info, cfg)
    local list
    if not info.groups then
        list = { { key = 1, slot = 1, filter = info.filter, count = info.count, perColumn = info.count, columns = 1 } }
    elseif cfg.sort == "group" then
        list = {}
        for i = 1, info.groups do
            list[i] = { key = i, slot = i, filter = tostring(i), count = info.groupSize, perColumn = info.groupSize,
                columns = 1 }
        end
    else
        list = { { key = 1, slot = 1, filter = ALL_GROUPS, count = info.count, perColumn = info.groupSize,
            columns = info.groups } }
    end
    if info.pets and cfg.showPets then
        list[#list + 1] = { key = "pets", pet = true, filter = info.groups and ALL_GROUPS or nil, count = info.count }
    end
    return list
end

-- Headers -------------------------------------------------------------------------------------

local function gridOf(info)
    local grid = grids[info.unit]
    if grid then return grid end
    local container = CreateFrame("Frame", "AuroFrames" .. info.name, UIParent)
    container:Hide()
    grid = { container = container, headers = {}, active = false, preview = false, failed = false }
    grids[info.unit] = grid
    return grid
end

local function headerName(info, spec)
    if spec.pet then return "AuroFrames" .. info.name .. "PetHeader" end
    if info.groups then return "AuroFrames" .. info.name .. "Header" .. spec.key end
    return "AuroFrames" .. info.name .. "Header"
end

local function build(grid, info, spec)
    local template = spec.pet and "SecureGroupPetHeaderTemplate" or "SecureGroupHeaderTemplate"
    local ok, header = pcall(CreateFrame, "Frame", headerName(info, spec), grid.container, template)
    if not ok or not header then
        if spec.pet then
            engine.Log:Warn("AuroFrames", "groups.pets", "The client has no secure pet header; "
                .. info.label:lower() .. " pets are not shown.")
        else
            grid.failed = true
            engine.Log:Warn("AuroFrames", "groups.header", "The client has no secure group header; Blizzard's "
                .. info.label:lower() .. " frames stay.")
        end
        return false
    end
    header.pet = spec.pet == true
    header:SetAttribute("template", "SecureUnitButtonTemplate")
    header:SetAttribute("templateType", "Button")
    header.cells = {}
    return header
end

-- Makes the buttons a header lacks now, out of combat, with oUF's starting
-- index trick: from a start below 1 the header makes a button for each slot,
-- even empty ones. The builder then adopts each; the header gives them units.
local function fill(header, info, count)
    if #header.cells >= count then return end
    header:SetAttribute("showSolo", true)
    header:SetAttribute("showPlayer", true)
    header:SetAttribute("groupFilter", nil)
    header:SetAttribute("unitsPerColumn", count)
    header:SetAttribute("maxColumns", 1)
    header:SetAttribute("startingIndex", 1 - count)
    header:Show()
    for i = #header.cells + 1, count do
        local button = header:GetAttribute("child" .. i)
        if not button then break end
        -- Hovering a cell brings its faded grid back (M5f).
        header.cells[i] = UnitFrame:Adopt("AuroFrames", button, nil, { watch = false,
            onEnter = function() frames:UpdateFader() end, onLeave = function() frames:UpdateFader() end })
    end
    header:SetAttribute("startingIndex", 1)
    if #header.cells < count then
        engine.Log:Warn("AuroFrames", "groups.cells", info.label .. ": the header made " .. #header.cells
            .. " of " .. count .. " buttons.")
    end
end

-- The header's own attributes. The last one set makes it run its update,
-- in secure code, with the cells' new sizes.
local function configureHeader(header, info, cfg, layout, spec)
    local party = info.kind == "party"
    header:SetAttribute("showParty", party)
    header:SetAttribute("showRaid", not party)
    header:SetAttribute("showPlayer", not party or cfg.showPlayer)
    header:SetAttribute("showSolo", party and cfg.showSolo)
    header:SetAttribute("groupFilter", spec.filter)
    if cfg.sort == "role" then
        header:SetAttribute("groupBy", "ASSIGNEDROLE")
        header:SetAttribute("groupingOrder", "TANK,HEALER,DAMAGER,NONE")
    else
        header:SetAttribute("groupBy", nil)
        header:SetAttribute("groupingOrder", nil)
    end
    header:SetAttribute("sortMethod", cfg.sort == "name" and "NAME" or "INDEX")
    header:SetAttribute("unitsPerColumn", layout.perColumn or spec.perColumn)
    header:SetAttribute("maxColumns", layout.columns or spec.columns)
    header:SetAttribute("columnAnchorPoint", layout.columnAnchorPoint)
    header:SetAttribute("columnSpacing", layout.columnSpacing)
    header:SetAttribute("xOffset", layout.xOffset)
    header:SetAttribute("yOffset", layout.yOffset)
    header:SetAttribute("point", layout.point)
end

-- Blizzard's header adds anchors to the buttons it uses but never clears the
-- old ones. With members already there (a login or /reload inside a raid, or
-- a new arrangement) a cell would keep its anchor for the last growth beside
-- the new one, and the rows would run down like a staircase. So the header is
-- hidden (its update waits) with its cells' anchors cleared while it changes,
-- and lays them out once when it shows again. Out of combat.
local function reconfigureHeader(header, ...)
    header:Hide()
    for _, cell in ipairs(header.cells) do cell:ClearAllPoints() end
    configureHeader(header, ...)
    header:Show()
end

local function stopHeader(header)
    header:Hide()
    header.used = false
    for _, cell in ipairs(header.cells) do
        if UnitFrame:IsActive(cell) then UnitFrame:Deactivate(cell) end
        if frames.handle then frames.handle:UnregisterClickFrame(cell) end
    end
end

-- Preview -------------------------------------------------------------------------------------
-- While the layout editor is open, sample members show where the grid goes:
-- plain frames, so they never touch the secure cells.

local SAMPLE_HEALTH = { 1, 0.62, 0.85, 0.4, 0.74, 0.93, 0.55 }

local function previewOf(grid, info)
    if grid.preview then return grid.preview end
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetFrameStrata("MEDIUM")
    holder.cells = {}
    for i = 1, info.previewCount or info.count do
        local cell = CreateFrame("Frame", nil, holder)
        engine.Skin:Flat(cell, "surface", "border")
        cell.fill = cell:CreateTexture(nil, "ARTWORK")
        cell.fill:SetTexture("Interface\\Buttons\\WHITE8X8")
        cell.text = cell:CreateFontString(nil, "OVERLAY")
        cell.text:SetJustifyH("LEFT")
        holder.cells[i] = cell
    end
    holder:Hide()
    grid.preview = holder
    return holder
end

local function layoutPreview(holder, info, db)
    local cfg = frames:UnitConfig(info.unit, db)
    local layout = frames:GridLayout(info, db)
    holder:SetSize(frames:GroupSize(info, db))
    frames:Position(holder, db.positions[info.unit])
    local colors = RAID_CLASS_COLORS or {}
    local shown = tonumber(cfg.previewSize) or #holder.cells
    for i, cell in ipairs(holder.cells) do
        cell:SetShown(i <= shown)
        cell:SetSize(cfg.width, cfg.height)
        cell:ClearAllPoints()
        if info.kind == "boss" then
            -- Three bosses of five, so the alignment shows.
            local point, x, y = frames:BossPoint(info, db, i, #holder.cells)
            cell:SetPoint(point, holder, point, x, y)
        else
            local k, g = (i - 1) % layout.perGroup, math.floor((i - 1) / layout.perGroup)
            cell:SetPoint(layout.corner, holder, layout.corner, k * layout.along[1] + g * layout.across[1],
                k * layout.along[2] + g * layout.across[2])
        end
        local color = colors[SAMPLES[(i - 1) % #SAMPLES + 1]] or { r = 0.5, g = 0.5, b = 0.5 }
        local health = SAMPLE_HEALTH[(i - 1) % #SAMPLE_HEALTH + 1]
        cell.fill:ClearAllPoints()
        cell.fill:SetPoint("TOPLEFT", cell, "TOPLEFT", 1, -1)
        cell.fill:SetSize(math.max(1, (cfg.width - 2) * health), math.max(1, cfg.height - 2 - cfg.powerHeight))
        cell.fill:SetVertexColor(color.r, color.g, color.b)
        UnitFrame:SetTextStyle(cell.text, cfg.textSize, db.textStyle)
        cell.text:ClearAllPoints()
        cell.text:SetPoint("LEFT", cell, "LEFT", 4, 0)
        cell.text:SetText((info.sample or info.label) .. " " .. i)
        -- The second member shows the debuff type badge (a magic debuff).
        local badge = cfg.dispelBadge and i == 2
        if badge and not cell.badge then
            cell.badgeOutline = cell:CreateTexture(nil, "OVERLAY", nil, 6)
            cell.badgeOutline:SetColorTexture(0, 0, 0, 1)
            cell.badge = cell:CreateTexture(nil, "OVERLAY", nil, 7)
        end
        if cell.badge then
            if badge then
                local size, magic = UnitFrame:BadgeSize(cfg.height), UnitFrame.DISPEL_COLORS.Magic
                cell.badgeOutline:ClearAllPoints()
                cell.badgeOutline:SetSize(size + 2, size + 2)
                cell.badgeOutline:SetPoint("TOPRIGHT", cell, "TOPRIGHT", -3, -2)
                cell.badge:SetSize(size, size)
                cell.badge:SetPoint("CENTER", cell.badgeOutline, "CENTER", 0, 0)
                cell.badge:SetColorTexture(magic[1], magic[2], magic[3], 1)
            end
            cell.badge:SetShown(badge)
            cell.badgeOutline:SetShown(badge)
        end
    end
end

function frames:UpdateGroupPreviews(db)
    local unlocked = engine.Layout:IsUnlocked()
    for _, info in ipairs(self.groups) do
        local grid = grids[info.unit]
        if grid then
            if unlocked and grid.active then
                local holder = previewOf(grid, info)
                layoutPreview(holder, info, db)
                holder:Show()
            elseif grid.preview then
                grid.preview:Hide()
            end
        end
    end
end

engine:On("LayoutUnlocked", function()
    if frames.db then frames:UpdateGroupPreviews(frames.db) end
end)

-- Apply ---------------------------------------------------------------------------------------

local function placeHeaders(grid, info, db)
    if info.kind == "boss" then frames:PlaceBosses(grid, info, db); return end
    local layout = frames:GridLayout(info, db)
    for _, header in pairs(grid.headers) do
        if header and header.used then
            header:ClearAllPoints()
            if header.pet then
                local anchor = petLayout(frames, info, db).anchor
                header:SetPoint(anchor[1], grid.container, anchor[2], anchor[3], anchor[4])
            else
                local slot = header.slot - 1
                header:SetPoint(layout.corner, grid.container, layout.corner, slot * layout.across[1],
                    slot * layout.across[2])
            end
        end
    end
end

-- Docked: the main tank list sits above AuroUI's raid grid, which must be
-- showing; its own saved spot is kept for when it is not.
function frames:IsDocked(info, db)
    if not info.dock or not db.units[info.unit].dock then return false end
    local target = grids[info.dock]
    return target ~= nil and target.active == true
end

function frames:PlaceGroups(db)
    for _, info in ipairs(self.groups) do
        local grid = grids[info.unit]
        if grid and grid.active then
            grid.container:SetSize(self:GroupSize(info, db))
            if self:IsDocked(info, db) then
                grid.container:ClearAllPoints()
                grid.container:SetPoint("BOTTOMLEFT", grids[info.dock].container, "TOPLEFT", 0,
                    db.units[info.unit].dockGap)
            else
                self:Position(grid.container, db.positions[info.unit])
            end
            placeHeaders(grid, info, db)
        end
    end
    self:UpdateGroupPreviews(db)
end

local function stopGrid(grid)
    grid.active = false
    if grid.bosses then frames:StopBosses(grid) end
    UnregisterStateDriver(grid.container, "visibility")
    grid.container:Hide()
    for _, header in pairs(grid.headers) do
        if header then stopHeader(header) end
    end
end

-- Starts (or reconfigures) a grid's headers; false when the client has none.
local function startGrid(self, grid, info, db)
    if info.kind == "boss" then return self:StartBosses(grid, info, db) end
    local cfg = frames:UnitConfig(info.unit, db)
    local layout = self:GridLayout(info, db)
    local shared = self:SharedFor(info, db)
    local wanted = {}
    -- A header only runs its update while visible, so the container shows
    -- while buttons are made; the visibility driver then decides.
    grid.container:Show()
    local petCfg = petConfig(info, cfg)
    for _, spec in ipairs(headerSpecs(info, cfg)) do
        local key = spec.key
        local header = grid.headers[key]
        if header == nil then
            header = build(grid, info, spec)
            grid.headers[key] = header
        end
        if not header and not spec.pet then return false end
        if header then
            wanted[key] = true
            fill(header, info, spec.count)
            header.slot, header.used = spec.slot, true
            for i, cell in ipairs(header.cells) do
                if i <= spec.count then
                    UnitFrame:Configure(cell, spec.pet and petCfg or cfg, shared)
                    if UnitFrame:IsActive(cell) then UnitFrame:Update(cell) else UnitFrame:Activate(cell) end
                    if self.handle then self.handle:RegisterClickFrame(cell) end
                elseif UnitFrame:IsActive(cell) then
                    UnitFrame:Deactivate(cell)
                    if self.handle then self.handle:UnregisterClickFrame(cell) end
                end
            end
            reconfigureHeader(header, info, cfg, spec.pet and petLayout(self, info, db) or layout, spec)
        end
    end
    -- Headers the current sort does not use (the raid's groups 2 to 8 while
    -- sorted as one list) stop; their buttons wait for a later change.
    for index, header in pairs(grid.headers) do
        if header and not wanted[index] and header.used ~= false then stopHeader(header) end
    end
    grid.active = true
    self:PlaceGroups(db)
    RegisterStateDriver(grid.container, "visibility", info.visibility)
    return true
end

local function applyGroup(self, info, db, shown)
    local cfg = db.units[info.unit]
    local display = shown and cfg.display or "blizzard"
    local owned = shown and self:OwnsGroup(info)
    local wantsOwn = owned and self:ShowsOwn(display)
    local grid = grids[info.unit]
    local built = false
    if wantsOwn then
        grid = gridOf(info)
        if not grid.failed then built = startGrid(self, grid, info, db) end
        if not built then stopGrid(grid) end
    elseif grid and grid.active then
        stopGrid(grid)
    end
    if self.handle and info.cleaner then
        -- Another group addon that owns the grid decides about Blizzard's.
        -- Without a header, Blizzard's frames stay.
        local hide = owned and (display == "hidden" or (display == "auro" and built))
        if hide then self.handle:HideBlizzard(info.cleaner) else self.handle:RestoreBlizzard(info.cleaner) end
    end
end

-- Brings every grid in line with db. shown: the module is on. Out of combat.
function frames:ApplyGroups(db, shown)
    for _, info in ipairs(self.groups) do applyGroup(self, info, db, shown) end
    self:UpdateGroupPreviews(db)
end

-- Another module took a grid over, or gave it back.
engine:On("CapabilityChanged", function(capability)
    for _, info in ipairs(frames.groups) do
        if info.capability == capability and frames.db and frames.handle then
            engine:WhenSafe("AuroFrames:groups", function()
                frames:ApplyGroups(frames.db, frames.handle:IsEnabled())
                engine.Layout:Refresh()
            end)
            return
        end
    end
end)

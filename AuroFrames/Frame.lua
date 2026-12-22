-- AuroFrames' solo frames: player, target, focus, pet and the targets of
-- targets. The engine builds them (AuroEngine.UnitFrame); this file places
-- them, picks each frame's type and asks the Cleaner for Blizzard's frames.
local _, frames = ...
local engine = AuroEngine
local UnitFrame = engine.UnitFrame

-- The Aurochs layout:
-- player and target 260 x 60 beside the action bars, 42 from their sides, with
-- their aura rows below. Their iron edge (3 outside the frame) tops out level
-- with the chat panel and the top of the three default bar rows (144): 81 + 60 + 3.
-- The pet above the player's outer edge. Above the target, two columns: the
-- focus on the right, its bull's head free to stick out like the target's, and
-- on the left the target of target with the focus target above it. The columns
-- are 10 apart and each frame leaves room for the aura rows and iron edge of
-- the one above it (dev/tests/frames.lua checks both). Positions are measured from the screen bottom, so they
-- move clear of a bottom panel. Portraits and markers sit on the outer side, as
-- Blizzard's player and target portraits do. Aura rows hang below each frame
-- into the room the layout leaves; no frame moves for them.
frames.units = {
    { unit = "player", name = "Player", width = 260, height = 60, powerHeight = 10, marker = "LEFT", portrait = "LEFT",
      position = { point = "BOTTOMRIGHT", relPoint = "BOTTOM", x = -280, y = 81 } },
    { unit = "target", name = "Target", width = 260, height = 60, powerHeight = 10, marker = "RIGHT", portrait = "RIGHT",
      cast = true,
      position = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 280, y = 81 } },
    { unit = "focus", name = "Focus", width = 135, height = 44, powerHeight = 7, marker = "RIGHT", portrait = "RIGHT",
      cast = true,
      position = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 405, y = 250 } },
    { unit = "pet", name = "Pet", width = 115, height = 37, powerHeight = 6, textSize = 10, marker = "LEFT",
      portrait = "LEFT",
      position = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = -540, y = 196 } },
    { unit = "targettarget", name = "TargetTarget", label = "Target of target", width = 115, height = 37,
      powerHeight = 6, textSize = 10, marker = "RIGHT", portrait = "RIGHT",
      position = { point = "BOTTOMRIGHT", relPoint = "BOTTOM", x = 395, y = 195.5 } },
    { unit = "focustarget", name = "FocusTarget", label = "Focus target", width = 115, height = 37,
      powerHeight = 6, textSize = 10, marker = "RIGHT", portrait = "RIGHT",
      position = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 280, y = 257 } },
}
local byUnit = {}
for _, info in ipairs(frames.units) do
    info.label = info.label or info.name
    info.main = info.unit == "player" or info.unit == "target" or info.unit == "focus"
    byUnit[info.unit] = info
end

-- Blizzard's Classic and Modern presets, by
-- layout key, captured at 1920x1080: each frame keeps the corner Blizzard
-- anchors. Other files add their frames. These layouts draw AuroUI's frames
-- at the size of Blizzard's visible frame (UnitConfig; see BOXES below), so
-- Blizzard's own spacing holds. The pet was hidden in the capture: it sits under
-- the player as the target of target does under the target. Blizzard's focus
-- is its small (0.75) frame; AuroUI draws the larger one (Edit Mode's "Use
-- larger frame"), so the focus target keeps the target of target's offset.
frames.layouts = {
    classic = {
        player = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 4, y = -4 },
        target = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 250, y = -4 },
        targettarget = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 374, y = -94 },
        pet = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 64, y = -94 },
        focus = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 500, y = -240 },
        focustarget = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 624, y = -330 },
    },
    modern = {
        player = { point = "BOTTOMRIGHT", relPoint = "BOTTOM", x = -300, y = 250 },
        target = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 300, y = 250 },
        targettarget = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 424, y = 183 },
        pet = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = -500, y = 183 },
        focus = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 520, y = 265 },
        focustarget = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 644, y = 226 },
    },
}
frames.created = {}
local created = frames.created
local unavailable = {}   -- unit -> true when the frame could not draw health

-- Frame types: AuroUI's frame, Blizzard's, both, or neither.
frames.displays = {
    { value = "auro", label = "AuroUI" },
    { value = "blizzard", label = "Blizzard" },
    { value = "both", label = "Both" },
    { value = "hidden", label = "Hidden" },
}

function frames:ShowsOwn(display)
    return display == "auro" or display == "both"
end

local function hidesNative(display)
    return display == "auro" or display == "hidden"
end

function frames:Position(frame, position)
    engine.Layout:Place(frame, position)
end

-- Module-wide options for one frame: its fixed sides, then db.
local function sharedFor(info, db)
    return setmetatable({ markerSide = info.marker, portraitSide = info.portrait }, { __index = db })
end
function frames:SharedFor(info, db) return sharedFor(info, db) end

-- Blizzard's frame boxes (232x100, 120x49) keep a clear margin round the
-- portrait and bars, where a neighbour may sit. AuroUI's flat frames take the
-- visible part only, at its place in Blizzard's box: box width, box height,
-- then the visible part's left, top, width and height.
local BOXES = {
    player = { 232, 100, 24, 19, 187, 60 }, target = { 232, 100, 17, 19, 189, 60 },
    focus = { 232, 100, 17, 19, 189, 60 },
    pet = { 120, 49, 5, 5, 115, 37 }, targettarget = { 120, 49, 5, 5, 115, 37 },
    focustarget = { 120, 49, 5, 5, 115, 37 },
}
-- The sizes Blizzard's layouts (Classic, Modern) give AuroUI's frames. Party
-- cells stack in a column and keep Blizzard's whole cell. Raid, main tank and
-- boss frames have no Blizzard counterpart here and keep the player's sizes.
frames.blizzardSizes = { party = { width = 120, height = 53 } }
for unit, box in pairs(BOXES) do
    frames.blizzardSizes[unit] = { width = box[5], height = box[6] }
    for _, spots in pairs(frames.layouts) do
        local spot = spots[unit]
        local left, right = box[3], box[1] - box[3] - box[5]
        local top, bottom = box[4], box[2] - box[4] - box[6]
        spot.x = spot.x + (spot.point:find("LEFT") and left or spot.point:find("RIGHT") and -right
            or (left - right) / 2)
        spot.y = spot.y + (spot.point:find("TOP") and -top or spot.point:find("BOTTOM") and bottom
            or (bottom - top) / 2)
    end
end

-- A frame's options in the current layout: in Blizzard's layouts Blizzard's
-- size wins over the player's own (which stays saved, for Aurochs); otherwise
-- db.units[unit] itself. AuroUI's look stays in every layout.
function frames:UnitConfig(unit, db)
    local cfg = db.units[unit]
    local size = engine.Layout:IsBlizzard() and self.blizzardSizes[unit]
    if not size then return cfg end
    return setmetatable({ width = size.width, height = size.height }, { __index = cfg })
end

function frames:ApplyPositions(db)
    for _, info in ipairs(self.units) do
        local frame = created[info.unit]
        if frame then self:Position(frame, db.positions[info.unit]) end
    end
end

-- When health cannot be drawn, Blizzard's frame comes back beside it until
-- the next settings change or reload, so the player never loses the unit.
local function fallBack(frame)
    local unit = frame.unitToken
    if unavailable[unit] then return end
    unavailable[unit] = true
    engine:WhenSafe("AuroFrames:fallback:" .. unit, function()
        if frames.handle and unavailable[unit] then frames.handle:RestoreBlizzard(unit) end
    end)
end

local function create(info)
    local frame = UnitFrame:Create("AuroFrames", "AuroFrames" .. info.name, info.unit, {
        onEnter = function() frames:UpdateFader() end,
        onLeave = function() frames:UpdateFader() end,
        onUnavailable = fallBack,
        onUnitChanged = function(self, unit)
            if self.castBar then engine.CastBar:SetUnit(self.castBar, unit) end
            if self.unitToken == "player" then frames:FollowVehicle() end
        end,
        onUpdate = function(self)
            if self.castBar then engine.CastBar:Update(self.castBar) end
            -- Horn frames By unit follow the unit's classification.
            engine.Theme:UpdateHorns(self)
        end,
    })
    frame.castBar = false
    if info.cast then frame.castBar = frames:CreateCastBar(frame) end
    created[info.unit] = frame
    return frame
end

-- /auro report: every unit shown as AuroUI's has its frame, drawing health.
function frames:SelfTest(add, db)
    local own = 0
    for _, info in ipairs(self.units) do
        local unit = info.unit
        if self:ShowsOwn(db.units[unit].display) then
            own = own + 1
            local frame = created[unit]
            if not (frame and UnitFrame:IsActive(frame)) then
                add("fail", "the " .. unit .. " frame is not built.")
            elseif unavailable[unit] then
                add("warn", "the " .. unit .. " frame cannot draw health; Blizzard's is shown beside it.")
            end
        end
    end
    add("pass", own .. " unit frame(s) of AuroUI's own.")
end

-- Brings every frame in line with db. shown: the module is on. Out of combat.
function frames:Apply(db, shown)
    for _, info in ipairs(self.units) do
        local unit = info.unit
        local cfg = db.units[unit]
        local display = shown and cfg.display or "blizzard"
        local frame = created[unit]
        unavailable[unit] = nil
        if self:ShowsOwn(display) then
            frame = frame or create(info)
            UnitFrame:Configure(frame, self:UnitConfig(unit, db), sharedFor(info, db))
            -- The Aurochs theme's horn frames: the main frames, the bull's head on the outer side.
            engine.Theme:SetHorns(frame, info.main and info.portrait or nil, info.unit)
            self:Position(frame, db.positions[unit])
            if UnitFrame:IsActive(frame) then UnitFrame:Update(frame) else UnitFrame:Activate(frame) end
            -- For click-casting (AuroClick binds registered unit buttons).
            if self.handle then self.handle:RegisterClickFrame(frame) end
            self:ConfigureFrameCast(frame, db, db.showCastBars)
        elseif frame then
            self:ConfigureFrameCast(frame, db, false)
            if UnitFrame:IsActive(frame) then UnitFrame:Deactivate(frame) end
            if self.handle then self.handle:UnregisterClickFrame(frame) end
        end
        if self.handle then
            if shown and hidesNative(display) then
                self.handle:HideBlizzard(unit)
            else
                self.handle:RestoreBlizzard(unit)
            end
        end
    end
    self:UpdateFader()
end

-- AuroFrames' solo frames: player, target, focus, pet and the targets of
-- targets. The engine builds them (AuroEngine.UnitFrame); this file places
-- them, picks each frame's type and asks the Cleaner for Blizzard's frames.
local _, frames = ...
local engine = AuroEngine
local UnitFrame = engine.UnitFrame

-- Blizzard's sizes (width, height, power bar) on EverSuit's Ever layout:
-- player and target 12 above the action stack, 250 either side of the
-- screen centre; pet and target of target hang 12 below their detail rows;
-- the focus sits 36 above the target with its own target beside it.
-- Positions are measured from the top of the action stack, so they follow
-- the bars' height. Portraits and markers sit on the outer side, as
-- Blizzard's player and target portraits do.
--
-- follow: the frame whose aura rows this one makes room for (M5d). The pet
-- and the target of target move down below the player's and target's rows
-- (dir -1). The focus lifts by its own rows, which would otherwise reach the
-- target's cast bar, and its target beside it lifts with it (dir 1).
frames.units = {
    { unit = "player", name = "Player", width = 187, height = 60, powerHeight = 10, marker = "LEFT", portrait = "LEFT",
      position = { point = "BOTTOMRIGHT", relPoint = "BOTTOM", x = -250, y = 12, stack = true } },
    { unit = "target", name = "Target", width = 189, height = 58, powerHeight = 10, marker = "RIGHT", portrait = "RIGHT",
      cast = true,
      position = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 250, y = 12, stack = true } },
    { unit = "focus", name = "Focus", width = 141, height = 44, powerHeight = 7, marker = "RIGHT", portrait = "RIGHT",
      cast = true, follow = { unit = "focus", dir = 1 },
      position = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 250, y = 106, stack = true } },
    { unit = "pet", name = "Pet", width = 115, height = 37, powerHeight = 6, textSize = 10, marker = "LEFT",
      portrait = "LEFT", follow = { unit = "player", dir = -1 },
      position = { point = "TOPRIGHT", relPoint = "BOTTOM", x = -250, y = -12, stack = true } },
    { unit = "targettarget", name = "TargetTarget", label = "Target of target", width = 115, height = 37,
      powerHeight = 6, textSize = 10, marker = "RIGHT", portrait = "RIGHT", follow = { unit = "target", dir = -1 },
      position = { point = "TOPLEFT", relPoint = "BOTTOM", x = 250, y = -12, stack = true } },
    { unit = "focustarget", name = "FocusTarget", label = "Focus target", width = 115, height = 37,
      powerHeight = 6, textSize = 10, marker = "RIGHT", portrait = "RIGHT", follow = { unit = "focus", dir = 1 },
      position = { point = "TOPLEFT", relPoint = "BOTTOM", x = 403, y = 150, stack = true } },
}
local byUnit = {}
for _, info in ipairs(frames.units) do
    info.label = info.label or info.name
    info.main = info.unit == "player" or info.unit == "target" or info.unit == "focus"
    byUnit[info.unit] = info
end
frames.created = {}
local created = frames.created
local unavailable = {}   -- unit -> true when the frame could not draw health

-- Frame types: AuroUI's frame, Blizzard's, both, or neither.
frames.displays = {
    { value = "ever", label = "AuroUI" },
    { value = "blizzard", label = "Blizzard" },
    { value = "both", label = "Both" },
    { value = "hidden", label = "Hidden" },
}

function frames:ShowsOwn(display)
    return display == "ever" or display == "both"
end

local function hidesNative(display)
    return display == "ever" or display == "hidden"
end

function frames:Position(frame, position)
    engine.Layout:Place(frame, position)
end

-- Module-wide options for one frame: its fixed sides, then db.
local function sharedFor(info, db)
    return setmetatable({ markerSide = info.marker, portraitSide = info.portrait }, { __index = db })
end
function frames:SharedFor(info, db) return sharedFor(info, db) end

-- The height of a frame's aura rows while AuroUI's frame shows (else 0).
function frames:AuraRoom(db, unit, shown)
    if not shown or not self:ShowsOwn(db.units[unit].display) then return 0 end
    return UnitFrame:AuraRoom(db.units[unit], sharedFor(byUnit[unit], db))
end

local function same(a, b) return math.abs(a - b) < 0.01 end

-- Frames still in their default slot make room for the aura rows they
-- follow; db.auraShift remembers the room given, so a later change moves
-- them again. A frame moved by hand stays where it was put.
function frames:ShiftForAuras(db, shown)
    for _, info in ipairs(self.units) do
        local follow = info.follow
        if follow then
            local unit = info.unit
            local position, default = db.positions[unit], info.position
            local last = db.auraShift[unit]
            if position.point == default.point and position.relPoint == default.relPoint and same(position.x, default.x)
                and position.stack == default.stack
                and (same(position.y, default.y) or same(position.y, default.y + follow.dir * last)) then
                local room = self:AuraRoom(db, follow.unit, shown)
                position.y = default.y + follow.dir * room
                db.auraShift[unit] = room
            end
        end
    end
end

function frames:ApplyPositions(db)
    self:ShiftForAuras(db, self.handle == nil or self.handle:IsEnabled())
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
        end,
    })
    frame.castBar = false
    if info.cast then frame.castBar = frames:CreateCastBar(frame) end
    created[info.unit] = frame
    return frame
end

-- Brings every frame in line with db. shown: the module is on. Out of combat.
function frames:Apply(db, shown)
    self:ShiftForAuras(db, shown)
    for _, info in ipairs(self.units) do
        local unit = info.unit
        local cfg = db.units[unit]
        local display = shown and cfg.display or "blizzard"
        local frame = created[unit]
        unavailable[unit] = nil
        if self:ShowsOwn(display) then
            frame = frame or create(info)
            UnitFrame:Configure(frame, cfg, sharedFor(info, db))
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

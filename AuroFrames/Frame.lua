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
frames.units = {
    { unit = "player", name = "Player", width = 187, height = 60, powerHeight = 10, marker = "LEFT", portrait = "LEFT",
      position = { point = "BOTTOMRIGHT", relPoint = "BOTTOM", x = -250, y = 12, stack = true } },
    { unit = "target", name = "Target", width = 189, height = 58, powerHeight = 10, marker = "RIGHT", portrait = "RIGHT",
      cast = true,
      position = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 250, y = 12, stack = true } },
    { unit = "focus", name = "Focus", width = 141, height = 44, powerHeight = 7, marker = "RIGHT", portrait = "RIGHT",
      cast = true,
      position = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 250, y = 106, stack = true } },
    { unit = "pet", name = "Pet", width = 115, height = 37, powerHeight = 6, textSize = 10, marker = "LEFT",
      portrait = "LEFT", position = { point = "TOPRIGHT", relPoint = "BOTTOM", x = -250, y = -12, stack = true } },
    { unit = "targettarget", name = "TargetTarget", label = "Target of target", width = 115, height = 37,
      powerHeight = 6, textSize = 10, marker = "RIGHT", portrait = "RIGHT",
      position = { point = "TOPLEFT", relPoint = "BOTTOM", x = 250, y = -12, stack = true } },
    { unit = "focustarget", name = "FocusTarget", label = "Focus target", width = 115, height = 37,
      powerHeight = 6, textSize = 10, marker = "RIGHT", portrait = "RIGHT",
      position = { point = "TOPLEFT", relPoint = "BOTTOM", x = 403, y = 150, stack = true } },
}
for _, info in ipairs(frames.units) do
    info.label = info.label or info.name
    info.main = info.unit == "player" or info.unit == "target" or info.unit == "focus"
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
            if self.castBar then frames:SetCastUnit(self.castBar, unit) end
        end,
        onUpdate = function(self)
            if self.castBar then frames:UpdateCastBar(self.castBar) end
        end,
    })
    frame.castBar = false
    if info.cast then
        -- Above the frame: below it hang the pet and the target of target.
        frame.castBar = frames:CreateCastBar(frame)
        frame.castBar:ClearAllPoints()
        frame.castBar:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 2)
        frame.castBar:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 2)
    end
    created[info.unit] = frame
    return frame
end

-- Module-wide options for one frame: its fixed sides, then db.
local function sharedFor(info, db)
    return setmetatable({ markerSide = info.marker, portraitSide = info.portrait }, { __index = db })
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
            UnitFrame:Configure(frame, cfg, sharedFor(info, db))
            self:Position(frame, db.positions[unit])
            if UnitFrame:IsActive(frame) then UnitFrame:Update(frame) else UnitFrame:Activate(frame) end
            -- For click-casting (AuroClick binds registered unit buttons).
            if self.handle then self.handle:RegisterClickFrame(frame) end
            if frame.castBar then
                self:SetCastUnit(frame.castBar, frame.unit)
                self:ConfigureCastBar(frame.castBar, db.showCastBars)
            end
        elseif frame then
            if frame.castBar then self:ConfigureCastBar(frame.castBar, false) end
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

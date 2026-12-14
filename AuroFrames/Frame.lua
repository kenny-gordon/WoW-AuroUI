-- AuroFrames' solo frames: player, target, focus, pet and the targets of
-- targets. The engine builds them (AuroEngine.UnitFrame); this file places
-- them, picks each frame's type and asks the Cleaner for Blizzard's frames.
local _, frames = ...
local engine = AuroEngine
local UnitFrame = engine.UnitFrame

-- The Aurochs layout, captured from EverSuit's profile (Docs/Reviews/Layouts-2026-12.md):
-- player and target 260 x 60 beside the action bars, 42 from their sides, with
-- their aura rows below; the pet above the player and the target of target
-- above the target, on their outer edges; the focus above the target and its
-- own target beside it. Positions are measured from the screen bottom, so they
-- move clear of a bottom panel. Portraits and markers sit on the outer side, as
-- Blizzard's player and target portraits do. Aura rows hang below each frame
-- into the room the layout leaves; no frame moves for them.
frames.units = {
    { unit = "player", name = "Player", width = 260, height = 60, powerHeight = 10, marker = "LEFT", portrait = "LEFT",
      position = { point = "BOTTOMRIGHT", relPoint = "BOTTOM", x = -280, y = 68 } },
    { unit = "target", name = "Target", width = 260, height = 60, powerHeight = 10, marker = "RIGHT", portrait = "RIGHT",
      cast = true,
      position = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 280, y = 70 } },
    { unit = "focus", name = "Focus", width = 141, height = 44, powerHeight = 7, marker = "RIGHT", portrait = "RIGHT",
      cast = true,
      position = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 280, y = 219.5 } },
    { unit = "pet", name = "Pet", width = 115, height = 37, powerHeight = 6, textSize = 10, marker = "LEFT",
      portrait = "LEFT",
      position = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = -540, y = 183 } },
    { unit = "targettarget", name = "TargetTarget", label = "Target of target", width = 115, height = 37,
      powerHeight = 6, textSize = 10, marker = "RIGHT", portrait = "RIGHT",
      position = { point = "BOTTOMRIGHT", relPoint = "BOTTOM", x = 540, y = 182.5 } },
    { unit = "focustarget", name = "FocusTarget", label = "Focus target", width = 115, height = 37,
      powerHeight = 6, textSize = 10, marker = "RIGHT", portrait = "RIGHT",
      position = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 425, y = 228 } },
}
local byUnit = {}
for _, info in ipairs(frames.units) do
    info.label = info.label or info.name
    info.main = info.unit == "player" or info.unit == "target" or info.unit == "focus"
    byUnit[info.unit] = info
end

-- Blizzard's Classic and Modern presets (Docs/Reviews/Layouts-2026-12.md), by
-- layout key, captured at 1920x1080: each frame keeps the corner Blizzard
-- anchors. Other files add their frames. These layouts draw Blizzard's frame
-- art at Blizzard's sizes (UnitConfig), so Blizzard's own spacing holds: as
-- on Blizzard's frames, a small frame may sit in a neighbour's empty corner
-- but never over its bars. The pet was hidden in the capture: it sits under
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

-- Blizzard's frame art each unit takes in Blizzard's layout style (Classic,
-- Modern): the engine's kinds (AuroEngine/UnitFrameArt.lua). Raid, main tank
-- and boss frames have no Blizzard counterpart here and stay flat.
frames.artKinds = {
    player = "player", target = "target", focus = "target",
    pet = "tot", targettarget = "tot", focustarget = "tot", party = "party",
}

-- A frame's options in the current layout's style: in Blizzard's style its
-- art, size and the options the art fixes win over the player's own (which
-- stay saved, for Aurochs); otherwise db.units[unit] itself.
function frames:UnitConfig(unit, db)
    local cfg = db.units[unit]
    local kind = engine.Layout:GetStyle() == "blizzard" and self.artKinds[unit]
    local options = kind and UnitFrame:ArtOptions(kind)
    if not options then return cfg end
    return setmetatable(options, { __index = cfg })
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
        end,
    })
    frame.castBar = false
    if info.cast then frame.castBar = frames:CreateCastBar(frame) end
    created[info.unit] = frame
    return frame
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

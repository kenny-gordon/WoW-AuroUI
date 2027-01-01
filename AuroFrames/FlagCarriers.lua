-- AuroFrames' flag carrier frames: in a battleground the client gives whoever
-- carries a flag (either side) the units arena1 to arena5, and Blizzard shows
-- them on its old arena frames under the minimap. AuroUI's are one of the
-- grids in Groups.lua, built by Bosses.lua as the boss frames are.
--
-- Two things differ from bosses. The grid shows only inside a battleground,
-- as arenas use the same units for opponents. And a carrier can be known but
-- out of sight: the unit no longer exists, so unit watching hides its frame,
-- while Blizzard keeps a grey one. A plain grey note takes the frame's place
-- then, which may show and hide in combat; there is no unit to click.
local _, frames = ...
local engine = AuroEngine
local UnitFrame = engine.UnitFrame

local ICON = "Interface\\TargetingFrame\\UI-PVP-"
local ICON_SIZE = 18

local function gridActive()
    local grid = frames.grids.flag
    return grid and grid.active and grid or nil
end

function frames:InBattleground()
    if type(IsInInstance) ~= "function" then return false end
    local ok, _, kind = pcall(IsInInstance)
    return ok and not engine.IsSecret(kind) and kind == "pvp"
end

-- The carrier's side, as the badge beside Blizzard's frame: a class color
-- does not say whose flag is being carried.
local function updateSide(frame)
    local ok, faction = pcall(UnitFactionGroup, frame.unit)
    local known = ok and not engine.IsSecret(faction) and (faction == "Horde" or faction == "Alliance")
    if known then frame.sideIcon:SetTexture(ICON .. faction) end
    frame.sideIcon:SetShown(known)
end

-- Known to the client, but not there to read.
local function outOfSight(unit)
    local ok, exists = pcall(UnitExists, unit)
    if not ok or engine.IsSecret(exists) or exists then return false end
    local read, guid = pcall(UnitGUID, unit)
    return read and (engine.IsSecret(guid) or type(guid) == "string")
end

local function updateNote(frame)
    local note = frame.note
    local shown = outOfSight(frame.unit)
    if shown then
        local ok, name = pcall(UnitFrame.DisplayName, UnitFrame, frame.unit)
        if not ok or (not engine.IsSecret(name) and (type(name) ~= "string" or name == "")) then name = "Flag carrier" end
        note.name:SetText(name)
    end
    note:SetShown(shown)
end

-- Adds the side badge and the note to a new frame (Bosses.lua). Out of combat.
function frames:DecorateCarrier(frame)
    -- The art fills the top left 40 of the texture's 64 pixels.
    local icon = frame.overlay:CreateTexture(nil, "OVERLAY")
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetTexCoord(0, 0.625, 0, 0.625)
    icon:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 1, -1)
    icon:Hide()
    frame.sideIcon = icon

    local note = CreateFrame("Frame", nil, frame:GetParent())
    note:SetAllPoints(frame)
    engine.Skin:Flat(note, "surface", "border")
    note.name = note:CreateFontString(nil, "OVERLAY")
    note.status = note:CreateFontString(nil, "OVERLAY")
    for _, text in ipairs({ note.name, note.status }) do
        UnitFrame:SetTextStyle(text, 11, "blizzard")
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        text:SetTextColor(0.6, 0.6, 0.6)
    end
    note.name:SetPoint("TOPLEFT", note, "TOPLEFT", 5, -4)
    note.name:SetPoint("RIGHT", note, "RIGHT", -4, 0)
    note.status:SetPoint("BOTTOMLEFT", note, "BOTTOMLEFT", 5, 4)
    note.status:SetText("Out of sight")
    note:Hide()
    frame.note = note
    frame:HookScript("OnShow", updateNote)
    frame:HookScript("OnHide", updateNote)
end

-- After a settings change, with the module's text style. Out of combat.
function frames:ConfigureCarrier(frame, cfg, style)
    for _, text in ipairs({ frame.note.name, frame.note.status }) do
        UnitFrame:SetTextStyle(text, cfg.textSize, style)
    end
    updateSide(frame)
    updateNote(frame)
end

function frames:UpdateCarrier(frame)
    updateSide(frame)
    updateNote(frame)
end

-- Shows the grid inside a battleground only. Its frames are secure, so a
-- change waits for combat to end.
function frames:ShowCarriers()
    engine:WhenSafe("AuroFrames:flagCarriers", function()
        local grid = gridActive()
        if grid then grid.container:SetShown(frames:InBattleground()) end
    end)
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(watcher.RegisterEvent, watcher, "ARENA_OPPONENT_UPDATE")
watcher:SetScript("OnEvent", function(_, event, unit)
    local grid = gridActive()
    if not grid then return end
    if event == "PLAYER_ENTERING_WORLD" then frames:ShowCarriers() end
    -- The flag changed hands, or its carrier came into or went out of sight.
    for _, frame in ipairs(grid.bosses) do
        if event == "PLAYER_ENTERING_WORLD" or engine.IsSecret(unit) or unit == frame.unit then
            if frame:IsShown() then UnitFrame:Update(frame) end
            updateNote(frame)
        end
    end
end)

-- AuroPlates: Blizzard's side of a nameplate (PLT-12). The plate's base frame
-- comes from C_NamePlate; Blizzard hands it a pooled unit frame for each unit
-- (plate.UnitFrame). The parts AuroPlates replaces go to alpha 0, their old
-- alpha recorded and given back when the unit leaves or AuroPlates turns off.
-- Blizzard's nameplate code never sets those parts' alpha (review), so no
-- hook is needed; nothing is written on Blizzard's frames but the alpha.
--
-- Kept: crowd control and loss of control, widgets, the soft-target icon,
-- the behind-camera icon, PvP classification art, and the aggro flare
-- (Blizzard animates its alpha, so it follows Blizzard's threat display
-- setting, on the settings page). Blizzard's buff and debuff lists are faded
-- only while AuroPlates' own aura row shows (PLT-07); Blizzard only shows
-- and hides them, never sets their alpha.
local _, plates = ...
local engine = AuroEngine
local isSecret = engine.IsSecret

local recorded = setmetatable({}, { __mode = "k" }) -- region -> its alpha before AuroPlates faded it

local function forbidden(region)
    if type(region) ~= "table" then return true end
    if type(region.IsForbidden) ~= "function" then return false end
    local ok, value = pcall(region.IsForbidden, region)
    return not ok or isSecret(value) or value == true
end
plates.Forbidden = forbidden

-- The base frame and its unit frame for unit, or nil (forbidden plates are
-- not given to addons).
function plates:FindPlate(unit)
    if not (C_NamePlate and type(C_NamePlate.GetNamePlateForUnit) == "function") then return end
    local ok, base = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or type(base) ~= "table" or forbidden(base) then return end
    local unitFrame = base.UnitFrame
    if type(unitFrame) ~= "table" or forbidden(unitFrame) then return base end
    return base, unitFrame
end

-- Plates that stay Blizzard's: your own (its class resource bars),
-- widget-only plates (objectives, vehicles), and soft-interact objects you
-- have not targeted.
function plates:KeepsBlizzard(unit)
    local call = self.Call
    if call(UnitIsUnit, unit, "player") == true then return true end
    if type(UnitNameplateShowsWidgetsOnly) == "function" then
        local ok, widgetsOnly = pcall(UnitNameplateShowsWidgetsOnly, unit)
        if not ok or isSecret(widgetsOnly) or widgetsOnly == true then return true end
    end
    return call(UnitIsUnit, unit, "softinteract") == true and call(UnitIsUnit, unit, "target") ~= true
end

-- Honor rank art shows when Blizzard says so; then the overlay drops its
-- own elite and rare marks. A hidden answer keeps Blizzard's.
function plates:ShowsPvPClassification(unitFrame)
    local frame = type(unitFrame) == "table" and unitFrame.ClassificationFrame
    if type(frame) ~= "table" or forbidden(frame) then return false end
    local test = frame.ShouldShowPvPClassificationIndicator
    if type(test) ~= "function" then return false end
    local ok, shown = pcall(test, frame)
    return not ok or isSecret(shown) or shown == true
end

local function fade(region)
    if recorded[region] == nil then
        local alpha = engine.SafeNumber(region:GetAlpha(), 1)
        recorded[region] = alpha
    end
    region:SetAlpha(0)
end

local function restore(region)
    local alpha = recorded[region]
    if alpha == nil then return end
    recorded[region] = nil
    if not forbidden(region) then region:SetAlpha(alpha) end
end

-- The parts of unitFrame the overlay replaces, for this overlay's state.
local function wanted(overlay, unitFrame)
    local db = plates.db
    local list = { unitFrame.HealthBarsContainer, unitFrame.name, unitFrame.LevelFrame, unitFrame.RaidTargetFrame }
    if overlay.levelShown then list[#list + 1] = unitFrame.PlayerLevelDiffFrame end
    if not overlay.pvpClassification then list[#list + 1] = unitFrame.ClassificationFrame end
    -- Blizzard's cast bar stays only when it is the chosen style.
    if not (db.showCast and db.castStyle == "blizzard") then list[#list + 1] = unitFrame.CastBarsContainer end
    -- Blizzard's buffs and debuffs give way to AuroPlates' aura row.
    local auras = unitFrame.AurasFrame
    if overlay.auraSet and not overlay.nameOnly and type(auras) == "table" and not forbidden(auras) then
        list[#list + 1] = auras.DebuffListFrame
        list[#list + 1] = auras.BuffListFrame
    end
    local set = {}
    for _, region in ipairs(list) do
        if type(region) == "table" and type(region.SetAlpha) == "function" and not forbidden(region) then
            set[region] = true
        end
    end
    return set
end

-- Fades what the overlay replaces and gives back what it no longer does.
function plates:SyncBlizzard(overlay)
    local faded = overlay.faded
    local set = overlay.active and overlay.unitFrame and wanted(overlay, overlay.unitFrame) or {}
    for region in pairs(faded) do
        if not set[region] then
            faded[region] = nil
            restore(region)
        end
    end
    for region in pairs(set) do
        if not faded[region] then
            faded[region] = true
            fade(region)
        end
    end
end

-- Gives back everything the overlay faded.
function plates:RestoreBlizzard(overlay)
    for region in pairs(overlay.faded) do
        overlay.faded[region] = nil
        restore(region)
    end
end

plates.recorded = recorded -- for tests

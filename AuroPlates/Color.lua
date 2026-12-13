-- AuroPlates: bar and name colors (PLT-03, PLT-04, PLT-09). The order is
-- EverPlates': a player's class, tapped grey, role-aware threat, the health
-- gradient, then reaction. Every value the client may hide is checked before
-- it is compared; hidden ones are drawn by the client, never read.
local addonName, plates = ...
local engine = AuroEngine
local isSecret, SafeNumber, SafeString = engine.IsSecret, engine.SafeNumber, engine.SafeString
local unpack = unpack or table.unpack

-- EverPlates' colors; each can be changed on the settings page.
plates.COLORS = {
    secure = { 0.20, 0.80, 0.30 },      -- a tank holding aggro
    losing = { 1.00, 0.55, 0.10 },      -- aggro changing hands
    warning = { 1.00, 1.00, 0.30 },     -- high threat without aggro
    aggro = { 1.00, 0.10, 0.10 },       -- damage holding aggro, or a tank that lost it
    offTank = { 0.60, 0.30, 1.00 },     -- another tank or your pet holds it
    tapped = { 0.50, 0.50, 0.50 },
    targetingMe = { 1.00, 0.30, 0.10 }, -- the outline on enemies targeting you
    execute = { 1.00, 0.45, 0.85 },     -- the bar in execute range
}
plates.COLOR_LABELS = {
    { key = "secure", label = "Tank holding aggro" },
    { key = "losing", label = "Aggro changing hands" },
    { key = "warning", label = "High threat" },
    { key = "aggro", label = "Aggro (damage) or lost aggro (tank)" },
    { key = "offTank", label = "Held by another tank" },
    { key = "tapped", label = "Tapped by others" },
    { key = "targetingMe", label = "Targeting you outline" },
    { key = "execute", label = "Execute range" },
}
local FALLBACK = { 0.6, 0.6, 0.6 }

-- The saved color for key, or the built-in one.
function plates:Color(key)
    local saved = self.db and type(self.db.threatColors) == "table" and self.db.threatColors[key]
    if engine.Appearance.IsColor(saved) then return saved end
    return self.COLORS[key]
end

-- Queries ----------------------------------------------------------------------------------------

local warned = {}
local function warn(key, message)
    if warned[key] then return end
    warned[key] = true
    engine.Log:Warn(addonName, "color." .. key, message)
end

-- fn(...) when it exists and answers readably; nil otherwise.
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then
        warn(tostring(fn), "A nameplate color query failed: " .. SafeString(value, "restricted error"))
        return nil
    end
    if isSecret(value) then return nil end
    return value
end
plates.Call = call

-- Role ----------------------------------------------------------------------------------------------

local function specializationRole()
    local info = _G.C_SpecializationInfo
    local slotOf = _G.GetSpecialization or (type(info) == "table" and info.GetSpecialization)
    local roleOf = _G.GetSpecializationRole or (type(info) == "table" and info.GetSpecializationRole)
    local slot = call(slotOf)
    if type(slot) == "number" then return call(roleOf, slot) end
end

-- "tank" or "damage" (healers count as damage: pulling aggro is their alarm too).
local function detectRole()
    local assigned = call(UnitGroupRolesAssigned, "player")
    if assigned == "TANK" then return "tank" end
    if assigned == "DAMAGER" or assigned == "HEALER" then return "damage" end
    if specializationRole() == "TANK" then return "tank" end
    return "damage"
end

function plates:RefreshRole()
    self.detectedRole = detectRole()
    return self.detectedRole
end

-- The manual role wins; automatic follows the group role, then the specialization.
function plates:PlayerRole()
    local manual = self.db and self.db.threatRole
    if manual == "tank" or manual == "damage" then return manual end
    return self.detectedRole or self:RefreshRole()
end

-- Units ----------------------------------------------------------------------------------------------

local function isPlayer(unit) return call(UnitIsPlayer, unit) == true end

-- Another tank, or your pet, is the unit's target.
local function offTanked(unit)
    local target = unit .. "target"
    if call(UnitExists, target) ~= true then return false end
    if call(UnitIsUnit, target, "player") ~= false then return false end
    if call(UnitIsUnit, target, "pet") == true then return true end
    return call(UnitGroupRolesAssigned, target) == "TANK"
end
plates.OffTanked = offTanked

-- An enemy whose target is you; tanks expect that, so only for the damage
-- role. A hidden comparison counts as not targeting.
function plates:TargetingMe(unit)
    if not (self.db.targetingMe and unit) or self:PlayerRole() == "tank" then return false end
    if call(UnitCanAttack, "player", unit) ~= true then return false end
    return call(UnitIsUnit, unit .. "target", "player") == true
end

local function lookup(colors, key)
    local entry = type(colors) == "table" and key ~= nil and colors[key]
    if type(entry) == "table" and type(entry.r) == "number" then return entry.r, entry.g, entry.b end
end

local function reactionColor(unit)
    local reaction = call(UnitReaction, unit, "player")
    local r, g, b = lookup(FACTION_BAR_COLORS, type(reaction) == "number" and reaction or nil)
    if r then return r, g, b end
    return unpack(FALLBACK)
end
plates.ReactionColor = function(_, unit) return reactionColor(unit) end

local function classColor(unit)
    local ok, _, class = pcall(UnitClass, unit)
    if ok and not isSecret(class) and type(class) == "string" then return lookup(RAID_CLASS_COLORS, class) end
end

-- Threat ----------------------------------------------------------------------------------------------

-- A readable 0-3 status when the detailed one is hidden: encounters hide it on
-- nameplate units, but the plain status, and the same unit read through
-- "target", stay readable (EverSuit's in-game finding).
local function readableStatus(unit)
    local status = SafeNumber(call(UnitThreatSituation, "player", unit))
    if status then return status end
    if unit ~= "target" and call(UnitIsUnit, unit, "target") == true and type(UnitDetailedThreatSituation) == "function" then
        local ok, _, targetStatus = pcall(UnitDetailedThreatSituation, "player", "target")
        if ok then return SafeNumber(targetStatus) end
    end
end

-- The color key for the unit's threat, or nil. With nothing readable, the
-- second result is the hidden tanking flag, for the client to draw, and the
-- third is true.
function plates:ThreatState(unit)
    if not self.db.threatColor then return nil end
    if type(UnitDetailedThreatSituation) ~= "function" then
        warn("threat", "Threat is unavailable on this client; plates use unit colors.")
        return nil
    end
    local ok, tanking, status = pcall(UnitDetailedThreatSituation, "player", unit)
    if not ok then
        warn("threatQuery", "Nameplate threat could not be read: " .. SafeString(tanking, "restricted error"))
        return nil
    end
    local known = SafeNumber(status)
    if known == nil and isSecret(status) then
        known = readableStatus(unit)
        if known == nil then
            if isSecret(tanking) then return nil, tanking, true end
            -- A readable tanking flag still picks the tanking color.
            if not rawequal(tanking, true) then return nil end
            return self:PlayerRole() == "tank" and "secure" or "aggro"
        end
    end
    if known == nil then return nil end
    status = known
    if self:PlayerRole() == "tank" then
        if status >= 3 then return "secure" end
        if status == 2 then return "losing" end
        if status == 1 then return "warning" end
        if self.db.offTankColor and offTanked(unit) then return "offTank" end
        return "aggro"
    end
    if status >= 3 then return "aggro" end
    if status == 2 then return "losing" end
    if status == 1 then return "warning" end
end

local function readablePercent(unit)
    local ok, current, maximum = pcall(function() return UnitHealth(unit), UnitHealthMax(unit) end)
    current, maximum = ok and SafeNumber(current), ok and SafeNumber(maximum)
    if current and maximum and maximum > 0 then return math.max(0, math.min(1, current / maximum)) end
end
plates.HealthPercent = function(_, unit) return readablePercent(unit) end

-- r, g, b and what chose them: "class", "tapped", a threat key,
-- "threatHidden" (fifth result: the hidden tanking flag),
-- "gradient", "gradientHidden" (the client paints it) or "reaction".
function plates:BarColor(unit)
    local db = self.db
    if isPlayer(unit) then
        local r, g, b = classColor(unit)
        if r then return r, g, b, "class" end
    end
    if db.tappedColor and call(UnitIsTapDenied, unit) == true then
        local c = self:Color("tapped")
        return c[1], c[2], c[3], "tapped"
    end
    local state, tanking, hidden = self:ThreatState(unit)
    if state then
        local c = self:Color(state)
        return c[1], c[2], c[3], state
    end
    if hidden then
        local r, g, b = reactionColor(unit)
        return r, g, b, "threatHidden", tanking
    end
    if db.healthGradient then
        local percent = readablePercent(unit)
        if percent then
            local r, g, b = engine.UnitFrame:HealthGradient(percent)
            return r, g, b, "gradient"
        end
        local r, g, b = engine.UnitFrame:HealthGradient(0.5)
        return r, g, b, "gradientHidden"
    end
    local r, g, b = reactionColor(unit)
    return r, g, b, "reaction"
end

-- Client color objects for a hidden tanking flag: tanking (green for tanks,
-- red for damage), otherwise the unit's reaction.
function plates:HiddenThreatColors(unit)
    if type(CreateColor) ~= "function" then return nil end
    local c = self:Color(self:PlayerRole() == "tank" and "secure" or "aggro")
    local r, g, b = reactionColor(unit)
    return CreateColor(c[1], c[2], c[3], 1), CreateColor(r, g, b, 1)
end

-- Name color: class for players, a lightened reaction for everyone else.
function plates:NameColor(unit)
    if isPlayer(unit) then
        local r, g, b = classColor(unit)
        if r then return r, g, b end
    end
    local r, g, b = reactionColor(unit)
    return r + (1 - r) * 0.35, g + (1 - g) * 0.35, b + (1 - b) * 0.35
end

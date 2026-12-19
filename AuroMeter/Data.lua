-- AuroMeter data (MTR-01 to MTR-03): displays, segments, number formatting
-- and the readers for the client's meter (C_DamageMeter), spell breakdowns,
-- death recaps and threat (UnitDetailedThreatSituation). Forever gives
-- addons no combat log, so these are the only sources.
--
-- In combat, values, names and spec icons can be restricted: they go to
-- bars and text untouched and are sorted, compared, formatted or reported
-- only when readable. Review: Docs/Reviews/M14-AuroMeter.md.
local addonName, meter = ...
local engine = AuroEngine
_G.AuroMeter = meter
meter.name = addonName
local IsSecret, SafeNumber, SafeString, CanAccessTable = engine.IsSecret, engine.SafeNumber, engine.SafeString,
    engine.CanAccessTable

local function enumValue(group, name, fallback)
    local enum = rawget(_G, "Enum")
    local values = type(enum) == "table" and enum[group]
    local value = type(values) == "table" and values[name]
    if type(value) == "number" then return value end
    return fallback
end

-- fallback: the documented enum value, for a client without Enum tables.
meter.modes = {
    { id = "damage", label = "Damage done", type = "DamageDone", fallback = 0, perSecond = true },
    { id = "healing", label = "Healing done", type = "HealingDone", fallback = 2, perSecond = true },
    { id = "absorbs", label = "Absorbs", type = "Absorbs", fallback = 4, perSecond = true },
    { id = "taken", label = "Damage taken", type = "DamageTaken", fallback = 7, perSecond = true },
    { id = "avoidable", label = "Avoidable damage", type = "AvoidableDamageTaken", fallback = 8, perSecond = true },
    { id = "interrupts", label = "Interrupts", type = "Interrupts", fallback = 5, count = true },
    { id = "dispels", label = "Dispels", type = "Dispels", fallback = 6, count = true },
    { id = "deaths", label = "Deaths", type = "Deaths", fallback = 9, count = true },
    { id = "enemies", label = "Enemy damage taken", type = "EnemyDamageTaken", fallback = 10, perSecond = true,
      noIcon = true },
    { id = "threat", label = "Threat", threat = true },
}

meter.SEGMENTS = {
    current = { label = "Current", type = "Current", fallback = 1 },
    overall = { label = "Overall", type = "Overall", fallback = 0 },
}

function meter:ModeType(mode)
    if mode.threat then return nil end
    return enumValue("DamageMeterType", mode.type, mode.fallback)
end

-- The threat display needs the threat API; the others the meter API.
function meter:IsModeAvailable(mode)
    if mode.threat then return type(rawget(_G, "UnitDetailedThreatSituation")) == "function" end
    return self:ModeType(mode) ~= nil
end

function meter:AvailableModes()
    local list = {}
    for _, mode in ipairs(self.modes) do
        if self:IsModeAvailable(mode) then list[#list + 1] = mode end
    end
    return list
end

function meter:ModeById(id)
    for _, mode in ipairs(self.modes) do
        if mode.id == id then return mode end
    end
end

-- Window methods (here and in Window.lua): self is a window, the main one
-- (meter itself) or meter.second. A window keeps its own state (frame, rows,
-- offset, history, info) and names its own saved keys in self.keys; the
-- shared look is meter.db. See the second window in Window.lua.

-- One of the window's own settings: mode, segment or position.
function meter:Setting(name)
    local db = meter.db
    return db and db[self.keys[name]]
end

-- The saved display, or the first one this client has.
function meter:Mode()
    local mode = meter:ModeById(self:Setting("mode"))
    if mode and meter:IsModeAvailable(mode) then return mode end
    return meter:AvailableModes()[1] or meter.modes[1]
end

-- A display id, or the start of an id or label ("heal", "damage t").
function meter:FindMode(text)
    text = SafeString(text, ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    local modes = self:AvailableModes()
    for _, mode in ipairs(modes) do
        if mode.id == text then return mode end
    end
    for _, mode in ipairs(modes) do
        if mode.id:sub(1, #text) == text or mode.label:lower():sub(1, #text) == text then return mode end
    end
end

-- Present, readable or not: a restricted value is never compared or tested.
local function present(value) return IsSecret(value) or value ~= nil end
meter.Present = present

-- Formatting -------------------------------------------------------------------------------------
-- Readable numbers are formatted here; restricted ones go through the
-- client's AbbreviateNumbers, which accepts them (and uses K, M and B too).

local function short(n)
    local size = math.abs(n)
    if size >= 1e9 then return string.format("%.2fB", n / 1e9) end
    if size >= 1e6 then return (string.format("%.1fM", n / 1e6):gsub("%.0M", "M")) end
    if size >= 1e3 then return (string.format("%.1fK", n / 1e3):gsub("%.0K", "K")) end
    return string.format("%d", math.floor(n + 0.5))
end
meter.Short = short

function meter.FormatTime(seconds)
    seconds = SafeNumber(seconds)
    if not seconds or seconds < 0 then return nil end
    seconds = math.floor(seconds + 0.5)
    if seconds >= 3600 then
        return string.format("%d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60),
            seconds % 60)
    end
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

function meter.StripRealm(name)
    return (SafeString(name, "Unknown"):gsub("%-.*$", ""))
end

local function abbreviate(value)
    local fn = rawget(_G, "AbbreviateNumbers")
    if type(fn) == "function" then return fn(value) end
    return value
end

-- A restricted number in a font string, abbreviated by the client.
function meter.SetRestricted(text, value)
    if pcall(function() text:SetText(abbreviate(value)) end) then return end
    if not pcall(text.SetText, text, value) then text:SetText("") end
end

-- Readable text for one entry, such as "1.2M (5.3K, 34%)"; nil when restricted.
function meter:ReadableAmount(entry, mode, info)
    local value = SafeNumber(entry.value)
    if not value then return nil end
    if entry.percent then return string.format("%d%%", math.floor(value + 0.5)) end
    local extras = {}
    local perSecond = mode.perSecond and SafeNumber(entry.perSecond)
    if perSecond and self.db.perSecond then extras[#extras + 1] = short(perSecond) end
    local total = info and SafeNumber(info.total)
    if self.db.showPercent and total and total > 0 then
        extras[#extras + 1] = (string.format("%.1f%%", value / total * 100):gsub("%.0%%", "%%"))
    end
    if #extras == 0 then return short(value) end
    return short(value) .. " (" .. table.concat(extras, ", ") .. ")"
end

function meter:SetAmountText(text, entry, mode, info)
    local readable = self:ReadableAmount(entry, mode, info)
    if readable then return text:SetText(readable) end
    local perSecond = entry.perSecond
    if mode.perSecond and self.db.perSecond and present(perSecond) and not entry.percent then
        -- The client's abbreviation keeps every decimal below 1000, so the
        -- rate is rounded by the format, which accepts restricted values.
        if pcall(function() text:SetFormattedText("%s (%.0f)", abbreviate(entry.value), perSecond) end) then return end
        if pcall(function() text:SetFormattedText("%s (%s)", abbreviate(entry.value), abbreviate(perSecond)) end) then
            return
        end
    end
    meter.SetRestricted(text, entry.value)
end

-- Entries ----------------------------------------------------------------------------------------
-- Reused between reads, so the one-second combat refresh does not make a
-- table per source per second. Rows keep their own copies.

local pool, list = {}, {}

local function acquire(n)
    local entry = pool[n]
    if entry then
        for key in pairs(entry) do entry[key] = nil end
    else
        entry = {}
        pool[n] = entry
    end
    list[n] = entry
    return entry
end

local function finish(count)
    for i = count + 1, #list do list[i] = nil end
    return list
end

-- Sorts by value when every value is readable; restricted data keeps the
-- client's order (largest first already).
local function sortReadable(entries)
    for _, entry in ipairs(entries) do
        if SafeNumber(entry.value) == nil then return false end
    end
    table.sort(entries, function(a, b) return a.value > b.value end)
    return true
end
meter.SortReadable = sortReadable

local function flag(value) return rawequal(value, true) end

-- Sessions ---------------------------------------------------------------------------------------

local function api() return rawget(_G, "C_DamageMeter") end

function meter:IsAvailable()
    local meterApi = api()
    if type(meterApi) ~= "table" or type(meterApi.GetCombatSessionFromType) ~= "function" then
        return false, "This client has no damage meter."
    end
    if type(meterApi.IsDamageMeterAvailable) == "function" then
        local ok, available, reason = pcall(meterApi.IsDamageMeterAvailable)
        if not ok then return false, "Could not check the damage meter." end
        if IsSecret(available) or type(available) ~= "boolean" then
            return false, "The damage meter's state is unknown."
        end
        if not available then return false, SafeString(reason, "The damage meter is unavailable right now.") end
    end
    return true
end

function meter:SessionType(key)
    local segment = self.SEGMENTS[key] or self.SEGMENTS.current
    return enumValue("DamageMeterSessionType", segment.type, segment.fallback)
end

-- Past fights, newest first. Each field is checked, so a restricted entry
-- is skipped instead of raising an error.
-- The second result is false when the list could not be read.
function meter:GetHistory()
    local meterApi, out = api(), {}
    if type(meterApi) ~= "table" or type(meterApi.GetAvailableCombatSessions) ~= "function"
        or type(meterApi.GetCombatSessionFromID) ~= "function" then return out, true end
    local ok, sessions = pcall(meterApi.GetAvailableCombatSessions)
    if not ok or not CanAccessTable(sessions) then return out, false end
    for _, session in ipairs(sessions) do
        local id = CanAccessTable(session) and SafeNumber(session.sessionID)
        if id then
            out[#out + 1] = { id = id, name = SafeString(session.name), duration = SafeNumber(session.durationSeconds) }
        end
    end
    table.sort(out, function(a, b) return a.id > b.id end)
    return out, true
end

-- Unknown (true) while the list is restricted, so a browsed fight survives combat.
function meter:HasHistory(id)
    local sessions, readable = self:GetHistory()
    if not readable then return true end
    for _, session in ipairs(sessions) do
        if session.id == id then return true end
    end
    return false
end

function meter:SegmentLabel()
    local history = self.history
    if history then return history.name or ("Fight " .. history.id) end
    return (meter.SEGMENTS[self:Setting("segment")] or meter.SEGMENTS.current).label
end

local function callSession(self, mode)
    local meterApi, meterType = api(), meter:ModeType(mode)
    if self.history then return pcall(meterApi.GetCombatSessionFromID, self.history.id, meterType) end
    return pcall(meterApi.GetCombatSessionFromType, meter:SessionType(self:Setting("segment")), meterType)
end

local function duration(self, session)
    if self.history then return SafeNumber(session.durationSeconds) or self.history.duration end
    local meterApi = api()
    if type(meterApi.GetSessionDurationSeconds) == "function" then
        local ok, seconds = pcall(meterApi.GetSessionDurationSeconds, meter:SessionType(self:Setting("segment")))
        if ok and SafeNumber(seconds) then return seconds end
    end
    return SafeNumber(session.durationSeconds)
end

-- Returns entries, or nil and a reason; and info: the bar maximum, the
-- session total and its duration (the first two may be restricted).
function meter:ReadMeter(mode)
    local ok, reason = meter:IsAvailable()
    if not ok then return nil, reason end
    local called, session = callSession(self, mode)
    if not called then return nil, "Could not read the meter." end
    if IsSecret(session) or (type(session) == "table" and not CanAccessTable(session)) then
        return nil, "Meter data is restricted right now."
    end
    if type(session) ~= "table" then return nil, "No meter data for this segment." end
    local sources = session.combatSources
    if present(sources) and not CanAccessTable(sources) then return nil, "Meter data is restricted right now." end
    local count = 0
    for _, source in ipairs(sources or {}) do
        if not CanAccessTable(source) then
            finish(0)
            return nil, "Meter data is restricted right now."
        end
        count = count + 1
        local entry = acquire(count)
        entry.name, entry.value = source.name, source.totalAmount
        entry.class = SafeString(source.classFilename)
        if mode.perSecond then entry.perSecond = source.amountPerSecond end
        entry.isPlayer = flag(source.isLocalPlayer)
        if not mode.noIcon then entry.icon = source.specIconID end
        entry.guid = SafeString(source.sourceGUID)
        entry.creatureID = SafeNumber(source.sourceCreatureID)
        -- 0: no recap.
        local recapID = SafeNumber(source.deathRecapID)
        entry.deathRecapID = recapID and recapID > 0 and recapID or nil
    end
    local entries = finish(count)
    sortReadable(entries)
    for i, entry in ipairs(entries) do entry.rank = i end
    return entries, nil, { max = session.maxAmount, total = session.totalAmount, duration = duration(self, session) }
end

-- Spells -----------------------------------------------------------------------------------------

function meter.SpellName(id)
    if not id then return nil end
    local spell = rawget(_G, "C_Spell")
    if type(spell) == "table" and type(spell.GetSpellName) == "function" then
        local ok, name = pcall(spell.GetSpellName, id)
        if ok and SafeString(name) then return name end
    end
    if type(spell) == "table" and type(spell.GetSpellInfo) == "function" then
        local ok, info = pcall(spell.GetSpellInfo, id)
        if ok and CanAccessTable(info) and SafeString(info.name) then return info.name end
    end
    local getInfo = rawget(_G, "GetSpellInfo")
    if type(getInfo) == "function" then
        local ok, name = pcall(getInfo, id)
        if ok and SafeString(name) then return name end
    end
end

-- One source's spells, largest first, up to limit. Returns spells, whether
-- any were restricted, and the source's total when readable.
function meter:ReadBreakdown(mode, entry, limit)
    local meterApi = api()
    if mode.threat or not entry or type(meterApi) ~= "table" then return nil end
    -- A source without a readable GUID or creature ID: restricted in combat.
    if not (entry.guid or entry.creatureID) then return nil, true end
    local meterType, ok, source = meter:ModeType(mode), false, nil
    if self.history then
        if type(meterApi.GetCombatSessionSourceFromID) ~= "function" then return nil end
        ok, source = pcall(meterApi.GetCombatSessionSourceFromID, self.history.id, meterType, entry.guid,
            entry.creatureID)
    else
        if type(meterApi.GetCombatSessionSourceFromType) ~= "function" then return nil end
        local sessionType = meter:SessionType(self:Setting("segment"))
        ok, source = pcall(meterApi.GetCombatSessionSourceFromType, sessionType, meterType, entry.guid,
            entry.creatureID)
    end
    if not ok or type(source) ~= "table" then return nil, true end
    if not CanAccessTable(source) then return nil, true end
    local combatSpells = source.combatSpells
    if not CanAccessTable(combatSpells) then return nil, true end
    local spells, restricted = {}, false
    for _, spell in ipairs(combatSpells) do
        local readable = CanAccessTable(spell)
        local id = readable and SafeNumber(spell.spellID)
        local amount = readable and SafeNumber(spell.totalAmount)
        if id and amount then
            spells[#spells + 1] = { id = id, amount = amount, name = meter.SpellName(id) or ("Spell " .. id),
                creature = SafeString(spell.creatureName) }
        else
            restricted = true
        end
    end
    table.sort(spells, function(a, b) return a.amount > b.amount end)
    for i = #spells, (limit or 6) + 1, -1 do spells[i] = nil end
    return spells, restricted, SafeNumber(source.totalAmount)
end

-- Death recaps -----------------------------------------------------------------------------------
-- Blizzard's recap for a death in the Deaths display. The event fields are
-- not documented: the names EverMeter read are tried, and what cannot be
-- read is left out.

local MAX_EVENTS = 10

local function recapApi()
    local recap = rawget(_G, "C_DeathRecap")
    if type(recap) == "table" and type(recap.GetRecapEvents) == "function" then return recap end
end
meter.HasRecapAPI = function() return recapApi() ~= nil end

local function number(t, ...)
    for i = 1, select("#", ...) do
        local value = SafeNumber(t[select(i, ...)])
        if value then return value end
    end
end

local function text(t, ...)
    for i = 1, select("#", ...) do
        local value = SafeString(t[select(i, ...)])
        if value then return value end
    end
end

-- Returns the hits (newest first, killing blow on top), the maximum health,
-- and whether anything was restricted.
function meter:ReadDeathRecap(recapID)
    local recap = recapApi()
    if not (recapID and recap) then return nil end
    local ok, events = pcall(recap.GetRecapEvents, recapID)
    if not ok or not CanAccessTable(events) then return nil, nil, true end
    local maxHealth
    if type(recap.GetRecapMaxHealth) == "function" then
        local got, value = pcall(recap.GetRecapMaxHealth, recapID)
        maxHealth = got and SafeNumber(value) or nil
    end
    local hits, restricted, latest = {}, false, nil
    for _, event in ipairs(events) do
        if CanAccessTable(event) then
            local time = number(event, "timestamp")
            if time and (not latest or time > latest) then latest = time end
            hits[#hits + 1] = {
                time = time, amount = number(event, "amount"), overkill = number(event, "overkill"),
                health = number(event, "currentHP"),
                spell = text(event, "spellName") or meter.SpellName(number(event, "spellId", "spellID"))
                    or text(event, "environmentalType")
                    or (text(event, "event") == "SWING_DAMAGE" and "Melee") or nil,
                source = text(event, "sourceName"),
            }
        else
            restricted = true
        end
    end
    table.sort(hits, function(a, b) return (a.time or 0) > (b.time or 0) end)
    for i = #hits, MAX_EVENTS + 1, -1 do hits[i] = nil end
    for _, hit in ipairs(hits) do
        if hit.time and latest then hit.ago = latest - hit.time end
        if not (hit.spell and hit.amount) then restricted = true end
    end
    return hits, maxHealth, restricted
end

-- Blizzard's own recap window, which can show what addons cannot read.
function meter.CanOpenNativeRecap()
    return type(rawget(_G, "DeathRecapFrame_OpenRecap")) == "function"
end

function meter.OpenNativeRecap(recapID)
    local open = rawget(_G, "DeathRecapFrame_OpenRecap")
    if type(open) ~= "function" or not recapID then return false end
    return (pcall(open, recapID))
end

-- Threat (MTR-02) --------------------------------------------------------------------------------
-- On the target, or on the target's target when the target is friendly.

local function attackable(unit)
    if not UnitExists(unit) then return false end
    local canAttack = rawget(_G, "UnitCanAttack")
    if type(canAttack) ~= "function" then return unit == "target" end
    local ok, can = pcall(canAttack, "player", unit)
    return ok and (IsSecret(can) or can) and true or false
end

function meter:ThreatUnit()
    if attackable("target") then return "target" end
    if attackable("targettarget") then return "targettarget" end
end

local function inRaid() return type(rawget(_G, "IsInRaid")) == "function" and IsInRaid() and true or false end
local function inGroup() return type(rawget(_G, "IsInGroup")) == "function" and IsInGroup() and true or false end
meter.InRaid, meter.InGroup = inRaid, inGroup

local function groupUnits()
    local units = {}
    if inRaid() then
        for i = 1, 40 do units[#units + 1] = "raid" .. i end
        for i = 1, 40 do units[#units + 1] = "raidpet" .. i end
    else
        units[1], units[2] = "player", "pet"
        if inGroup() then
            for i = 1, 4 do units[#units + 1] = "party" .. i end
            for i = 1, 4 do units[#units + 1] = "partypet" .. i end
        end
    end
    return units
end

function meter:ReadThreat()
    local detailed = rawget(_G, "UnitDetailedThreatSituation")
    if type(detailed) ~= "function" then return nil, "This client has no threat information." end
    local mob = self:ThreatUnit()
    if not mob then
        finish(0)
        return nil, "Target an enemy to see threat."
    end
    local count = 0
    for _, unit in ipairs(groupUnits()) do
        if UnitExists(unit) then
            local ok, tanking, status, scaled, raw, threat = pcall(detailed, unit, mob)
            if ok and present(scaled) then
                local _, class = UnitClass(unit)
                count = count + 1
                local entry = acquire(count)
                entry.name, entry.value, entry.percent = UnitName(unit), scaled, true
                entry.class = SafeString(class)
                entry.isPlayer = unit == "player" or rawequal(UnitIsUnit(unit, "player"), true)
                entry.tanking, entry.status = flag(tanking), SafeNumber(status)
                entry.raw, entry.threat = raw, threat
            end
        end
    end
    local entries = finish(count)
    if count == 0 then return nil, "No threat on this target." end
    sortReadable(entries)
    for i, entry in ipairs(entries) do entry.rank = i end
    return entries, nil, { max = 100, target = SafeString(UnitName(mob)) }
end

function meter:Read(mode)
    mode = mode or self:Mode()
    if mode.threat then return meter:ReadThreat() end
    return self:ReadMeter(mode)
end

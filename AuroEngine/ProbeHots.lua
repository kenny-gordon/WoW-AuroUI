-- The HoT and DoT part of /auro probe: what the client tells addons about
-- your own heals and damage over time, in and out of combat, so the cast
-- ledger is built on facts. Your last casts are noted as they happen (spell,
-- target name, whether either was restricted, the place); the probe prints
-- them with each spell's restriction level and what its text parses to.
-- Nothing is saved, and nothing is noted for anyone else's casts.
local _, engine = ...
local Probe = engine.Probe
local isSecret = engine.IsSecret

local KEEP = 12
local casts = {}
Probe.casts = casts

local function shown(value)
    if isSecret(value) then return "restricted" end
    if value == nil then return "nil" end
    return tostring(value)
end

local function try(fn, ...)
    if type(fn) ~= "function" then return "missing" end
    local ok, value = pcall(fn, ...)
    if not ok then return "error" end
    return shown(value)
end

-- Where you are: an instance type and the restrictions now in force.
local function place()
    local parts = {}
    if type(IsInInstance) == "function" then
        local ok, inside, kind = pcall(IsInInstance)
        parts[#parts + 1] = ok and (inside == true and tostring(kind) or "outside") or "?"
    end
    parts[#parts + 1] = InCombatLockdown() and "combat" or "no combat"
    local chat = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if type(chat) == "function" then parts[#parts + 1] = "chat lockdown " .. try(chat) end
    return table.concat(parts, ", ")
end

local function note(entry)
    table.insert(casts, 1, entry)
    casts[KEEP + 1] = nil
end

local function sent(unit, target, castGUID, spellID)
    if unit ~= "player" then return end
    note({ event = "SENT", spell = shown(spellID), target = isSecret(target) and "restricted"
        or (target == nil or target == "") and "none" or "a name", place = place(),
        id = not isSecret(spellID) and spellID or nil })
end

-- After a cast: can the frames' units still be compared with your target?
local function succeeded(unit, castGUID, spellID)
    if unit ~= "player" then return end
    local ok, exists = pcall(UnitExists, "party1")
    local compare = ok and exists == true and try(UnitIsUnit, "target", "party1") or "no party1"
    note({ event = "SUCCEEDED", spell = shown(spellID), place = place(), compare = compare,
        id = not isSecret(spellID) and spellID or nil })
end

local watcher = CreateFrame("Frame")
Probe.castWatcher = watcher
for _, event in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED" }) do
    if watcher.RegisterUnitEvent then watcher:RegisterUnitEvent(event, "player") else watcher:RegisterEvent(event) end
end
watcher:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_SPELLCAST_SENT" then sent(...) else succeeded(...) end
end)

local LEVELS = { [0] = "never restricted", [1] = "always restricted", [2] = "restricted by context" }
local function secrecy(fn, id)
    local text = try(fn, id)
    return LEVELS[tonumber(text)] or text
end

-- What a spell's text parses to, for checking against the ticks seen.
local function parsed(id)
    local estimates = engine.UnitFrame and engine.UnitFrame.Estimates
    if not estimates then return "no parser" end
    local entry = estimates:Spell(id)
    if not entry then return "nothing parsed" end
    return string.format("%s every %s sec%s", tostring(entry.tick), tostring(entry.period),
        entry.ticks and (", " .. entry.ticks .. " ticks") or "")
end

-- Your auras on a unit as the raid-frame HoT filter sees them, when readable.
local function hotNames(unit)
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if type(get) ~= "function" then return "missing" end
    local names = {}
    for index = 1, 40 do
        local ok, aura = pcall(get, unit, index, "HELPFUL|PLAYER|RAID_IN_COMBAT")
        if not ok then return "error" end
        if not isSecret(aura) and aura == nil then break end
        if isSecret(aura) or not engine.CanAccessTable(aura) then return "restricted" end
        names[#names + 1] = shown(aura.name)
    end
    return #names > 0 and table.concat(names, ", ") or "none"
end

-- Aura instance lists and durations: readable in combat, or locked?
local function instances(unit)
    local list = C_UnitAuras and C_UnitAuras.GetUnitAuraInstanceIDs
    if type(list) ~= "function" then return "missing" end
    local ok, ids = pcall(list, unit, "HELPFUL|PLAYER")
    if not ok then return "error" end
    if isSecret(ids) then return "restricted list" end
    if type(ids) ~= "table" then return shown(ids) end
    local first = ids[1]
    if first == nil then return "none" end
    if isSecret(first) then return #ids .. ", ids restricted" end
    return #ids .. ", duration " .. try(C_UnitAuras.GetAuraDuration, unit, first)
end

function Probe:HotLines()
    local lines = {}
    local function add(text) lines[#lines + 1] = text end
    add("== HoTs and DoTs ==")
    add("Now: " .. place())
    for _, unit in ipairs({ "player", "target" }) do
        local ok, exists = pcall(UnitExists, unit)
        if ok and exists == true then
            add(unit .. ": incoming heals " .. try(UnitGetIncomingHeals, unit) .. "; your HoTs (raid filter) "
                .. hotNames(unit) .. "; your aura instances " .. instances(unit))
        end
    end
    local secrets = type(C_Secrets) == "table" and C_Secrets or {}
    local seen = {}
    if #casts == 0 then add("No casts noted yet: cast your HoTs and DoTs, then run /auro probe again.") end
    for _, entry in ipairs(casts) do
        local line = entry.event .. " spell " .. entry.spell .. (entry.target and (", target " .. entry.target) or "")
            .. (entry.compare and (", target vs party1 " .. entry.compare) or "") .. " (" .. entry.place .. ")"
        add(line)
        if entry.id and not seen[entry.id] then seen[entry.id] = true end
    end
    for id in pairs(seen) do
        local name = C_Spell and C_Spell.GetSpellName and try(C_Spell.GetSpellName, id) or "?"
        add("Spell " .. id .. " " .. name .. ": aura " .. secrecy(secrets.GetSpellAuraSecrecy, id) .. ", cast "
            .. secrecy(secrets.GetSpellCastSecrecy, id) .. ", text " .. parsed(id))
    end
    add("")
    return lines
end

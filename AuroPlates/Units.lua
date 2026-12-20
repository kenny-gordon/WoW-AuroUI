-- AuroPlates' own colors and sizes for chosen mobs (PLT-14): a dangerous
-- caster in red and larger, an add to ignore smaller. Mobs are kept by NPC ID
-- (from the unit's GUID), so every copy of that mob matches, in the profile's
-- db.units. When the client hides a GUID (in some instances, in combat) the
-- plate keeps its usual color and size; it never guesses from the name.
local _, plates = ...
local engine = AuroEngine
local SafeString = engine.SafeString

plates.UNIT_SCALE = { 0.5, 2 }
plates.MAX_UNITS = 200
-- Named colors for /auro plates unit color.
plates.UNIT_COLORS = {
    red = { 0.9, 0.15, 0.15 }, orange = { 1, 0.5, 0.1 }, yellow = { 1, 0.85, 0.1 }, green = { 0.2, 0.8, 0.3 },
    blue = { 0.2, 0.5, 1 }, purple = { 0.65, 0.3, 0.9 }, pink = { 1, 0.4, 0.7 }, white = { 1, 1, 1 },
    grey = { 0.5, 0.5, 0.5 },
}

-- The NPC ID in a creature or vehicle GUID; nil for players, pets and hidden GUIDs.
function plates.NpcID(unit)
    local get = rawget(_G, "UnitGUID")
    if type(get) ~= "function" then return nil end
    local ok, guid = pcall(get, unit)
    guid = ok and SafeString(guid) or nil
    if not guid then return nil end
    local kind, id = guid:match("^(%a+)%-[^-]*%-[^-]*%-[^-]*%-[^-]*%-(%d+)")
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return tonumber(id)
end

-- The unit's own entry ({ name, color, scale }), or nil.
function plates:UnitEntry(unit)
    local units = self.db and self.db.units
    if not units or next(units) == nil then return nil end
    local id = plates.NpcID(unit)
    return id and units[id] or nil
end

-- Adds or changes the entry for unit. field "color" ({ r, g, b }) or "scale"
-- (a number), or nil to forget the unit. Returns the entry and its NPC ID, or
-- nil and why.
function plates:SetUnitEntry(unit, field, value)
    local id = plates.NpcID(unit)
    if not id then return nil, "target a mob first (players and pets can't be chosen; the game may hide it here)." end
    local units = self.db.units
    if field == nil then
        units[id] = nil
        return true, id
    end
    local entry = units[id]
    if not entry then
        local count = 0
        for _ in pairs(units) do count = count + 1 end
        if count >= plates.MAX_UNITS then return nil, "the list is full (" .. plates.MAX_UNITS .. " mobs)." end
        local name = rawget(_G, "UnitName") and SafeString((UnitName(unit))) or nil
        entry = { name = name or ("NPC " .. id) }
        units[id] = entry
    end
    if field == "color" then
        entry.color = { value[1], value[2], value[3] }
    elseif field == "scale" then
        entry.scale = value
    end
    return entry, id
end

-- Lines for /auro plates unit list.
function plates:UnitLines()
    local list = {}
    for id, entry in pairs(self.db.units) do list[#list + 1] = { id = id, entry = entry } end
    table.sort(list, function(a, b) return a.entry.name < b.entry.name end)
    local lines = {}
    for _, item in ipairs(list) do
        local parts = {}
        if item.entry.color then
            local c = item.entry.color
            parts[#parts + 1] = string.format("|cff%02x%02x%02xcolor|r", math.floor(c[1] * 255 + 0.5),
                math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
        end
        if item.entry.scale then parts[#parts + 1] = string.format("size %.2f", item.entry.scale) end
        lines[#lines + 1] = item.entry.name .. " (" .. item.id .. "): " .. table.concat(parts, ", ")
    end
    return lines
end

-- Keeps well-formed entries. Returns true when it changed something.
function plates.RepairUnits(units)
    local bad = false
    for id, entry in pairs(units) do
        local ok = type(id) == "number" and type(entry) == "table" and type(entry.name) == "string"
        if ok and entry.color ~= nil and not engine.Appearance.IsColor(entry.color) then entry.color = nil; bad = true end
        if ok and entry.scale ~= nil and (type(entry.scale) ~= "number" or entry.scale ~= entry.scale
            or entry.scale < plates.UNIT_SCALE[1] or entry.scale > plates.UNIT_SCALE[2]) then
            entry.scale = nil
            bad = true
        end
        if not ok or (entry.color == nil and entry.scale == nil) then
            units[id] = nil
            bad = true
        end
    end
    return bad
end

-- AuroAlts data strings: every recorded character as one line of text, to
-- carry to another computer (or keep as a backup) and import there. Uses the
-- engine's profile string format (data only, checksummed, compressed).
--
-- Importing merges, character by character: a character the string has and
-- this computer lacks is added, and one both have keeps whichever record was
-- seen most recently. Nothing is deleted, and the character being played is
-- left alone, since it records itself.
local addonName, alts = ...
local engine = AuroEngine
local Data = alts.Data
local Share = {}
alts.Share = Share

local KIND, FORMAT = "alts", 1
local WHAT = "AuroUI alt data string"

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = copy(item) end
    return result
end

local function validKey(key)
    return type(key) == "string" and key ~= "" and #key <= 100 and not key:find("[%c|]")
end

local function seen(char) return tonumber(char and char.lastSeen) or 0 end

-- The string for every recorded character, or nil and a message.
function Share.Export(data)
    local codec = engine.ProfileShare
    if not data or not codec then return nil, "AuroAlts has no saved data yet." end
    if not next(data.chars) then return nil, "No characters are recorded yet." end
    local ok, text = pcall(function()
        return codec.Encode(codec.Serialize({ kind = KIND, format = FORMAT, addon = "AuroUI", exported = time(),
            chars = data.chars, items = data.items, craftableBy = data.craftableBy, recipeInfo = data.recipeInfo,
            hidden = data.hidden }))
    end)
    if not ok then return nil, "The characters could not be exported: " .. tostring(text) .. "." end
    return text
end

-- Reads a string without saving anything: the payload, or nil and a message.
function Share.Read(text)
    local codec = engine.ProfileShare
    if not codec then return nil, "AuroEngine is missing its string support. Reinstall AuroUI." end
    local payload, problem = codec.Decode(text, WHAT)
    if not payload then return nil, problem end
    local value, reason = codec.Deserialize(payload)
    if type(value) ~= "table" or (value.kind ~= nil and value.kind ~= KIND) then
        if type(value) == "table" and value.kind == "profile" then
            return nil, "This is a profile string. Import it under AuroUI settings, Profiles."
        end
        return nil, "The string could not be read" .. (reason and (": " .. reason) or "") .. "."
    end
    if type(value.format) ~= "number" or value.format > FORMAT then
        return nil, "This string was exported by a newer AuroUI. Update AuroUI here, then import it again."
    end
    if type(value.chars) ~= "table" then return nil, "The string holds no characters." end
    return value
end

-- Merges a read payload into data. current is the character being played
-- (skipped). Returns added, updated and kept counts.
function Share.Merge(data, incoming, current)
    local added, updated, kept = 0, 0, 0
    local taken = {}
    for key, char in pairs(incoming.chars) do
        if validKey(key) and type(char) == "table" and key ~= current then
            local mine = data.chars[key]
            if not mine then
                added = added + 1
                taken[key] = "added"
            elseif seen(char) > seen(mine) then
                updated = updated + 1
                taken[key] = "updated"
            else
                kept = kept + 1
            end
            if taken[key] then data.chars[key] = copy(char) end
        end
    end
    -- Who can craft what follows the records taken.
    for itemID, crafters in pairs(data.craftableBy) do
        for key in pairs(taken) do crafters[key] = nil end
        if not next(crafters) then data.craftableBy[itemID] = nil end
    end
    for itemID, crafters in pairs(type(incoming.craftableBy) == "table" and incoming.craftableBy or {}) do
        if type(itemID) == "number" and type(crafters) == "table" then
            for key, prof in pairs(crafters) do
                if taken[key] and type(prof) == "string" then
                    Data.Table(data.craftableBy, itemID)[key] = prof
                end
            end
        end
    end
    -- Shared caches only fill gaps; a character added hidden stays hidden.
    for _, field in ipairs({ "items", "recipeInfo" }) do
        for itemID, entry in pairs(type(incoming[field]) == "table" and incoming[field] or {}) do
            if type(itemID) == "number" and type(entry) == "table" and data[field][itemID] == nil then
                data[field][itemID] = copy(entry)
            end
        end
    end
    for key, hidden in pairs(type(incoming.hidden) == "table" and incoming.hidden or {}) do
        if taken[key] == "added" and hidden == true then data.hidden[key] = true end
    end
    Data.Repair(data)
    return added, updated, kept
end

-- Reads and merges a string; returns true and a summary, or false and a message.
function Share.Import(text)
    if not alts.data then return false, "AuroAlts has no saved data yet." end
    local incoming, problem = Share.Read(text)
    if not incoming then return false, problem end
    local added, updated, kept = Share.Merge(alts.data, incoming, alts.CurrentKey())
    local summary = added .. " added, " .. updated .. " updated, " .. kept .. " already up to date."
    engine.Log:Action(addonName, "alts.import", "Characters imported from text: " .. summary)
    alts.Window.Changed()
    return true, summary
end

function Share.ShowExport()
    local text, problem = Share.Export(alts.data)
    if not text then
        alts.Say(problem)
        engine.UI.ShowShareProblem("Export characters", problem)
        return nil, problem
    end
    return engine.UI.ShowShare("export", { title = "Export characters",
        note = "Press Ctrl+C to copy, then paste it into AuroAlts on your other computer (/auro alts import), "
            .. "or save it in a text file as a backup.",
        text = text, code = true })
end

function Share.ShowImport()
    return engine.UI.ShowShare("import", { title = "Import characters", noName = true,
        note = "Paste a string from /auro alts export (Ctrl+V). Characters are added or brought up to date; "
            .. "none are removed.",
        onImport = function(text) return Share.Import(text) end })
end

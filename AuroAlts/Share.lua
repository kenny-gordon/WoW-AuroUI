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

local KIND, FORMAT = "alts", 2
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

-- Compact form (format 2) -----------------------------------------------------------
-- What the other computer's client can look up itself (item names and icons,
-- what a recipe item teaches) is left out, and the long lists are packed:
--   items    "2589x20,3,40x2": sorted item IDs, each as the step from the one
--            before, with a count when it isn't 1;
--   recipes  one shared table, spell ID to "<item made>;<reagents>;<name>",
--            where reagents are "itemIDxcount,..." or "?" when unknown, and a
--            recipe that makes no item has "i<icon>" in its place; each
--            profession lists its spell IDs in known, as items are listed.
-- Format 1 held the saved tables as they are, and still imports.

local MAX_LIST = 20000

local function packList(counts)
    local ids, out, last = {}, {}, 0
    for id, amount in pairs(counts) do
        if type(id) ~= "number" or id % 1 ~= 0 or id < 1 or type(amount) ~= "number" or amount % 1 ~= 0 then return nil end
        ids[#ids + 1] = id
    end
    table.sort(ids)
    for i, id in ipairs(ids) do
        local amount = counts[id]
        out[i] = string.format("%d", id - last) .. (amount ~= 1 and string.format("x%d", amount) or "")
        last = id
    end
    return table.concat(out, ",")
end

local function unpackList(text)
    local counts, id, total = {}, 0, 0
    for step, amount in text:gmatch("(%d+)x?(%d*)") do
        total = total + 1
        if total > MAX_LIST then break end
        id = id + tonumber(step)
        counts[id] = tonumber(amount) or 1
    end
    return counts
end

-- A recipe as text, or nil when it holds something the text can't.
local function packRecipe(id, recipe)
    if type(id) ~= "number" or type(recipe) ~= "table" or type(recipe.name) ~= "string" or recipe.recipeID ~= id then
        return nil
    end
    local reagents = "?"
    if type(recipe.reagents) == "table" then
        local out = {}
        for i, need in ipairs(recipe.reagents) do
            if type(need.itemID) ~= "number" or type(need.count) ~= "number" then return nil end
            out[i] = string.format("%dx%d", need.itemID, need.count)
        end
        reagents = table.concat(out, ",")
    end
    local makes = type(recipe.itemID) == "number" and string.format("%d", recipe.itemID)
        or type(recipe.icon) == "number" and string.format("i%d", recipe.icon) or ""
    return makes .. ";" .. reagents .. ";"
        .. recipe.name
end

local function unpackRecipe(id, text)
    local kind, item, needs, name = tostring(text):match("^(i?)(%d*);([^;]*);(.+)$")
    if not name then return nil end
    local recipe = { recipeID = id, name = name }
    recipe[kind == "i" and "icon" or "itemID"] = tonumber(item)
    if needs ~= "?" then
        recipe.reagents = {}
        for itemID, amount in needs:gmatch("(%d+)x(%d+)") do
            recipe.reagents[#recipe.reagents + 1] = { itemID = tonumber(itemID), count = tonumber(amount) }
        end
    end
    return recipe
end

local function compact(data)
    local chars, shared = {}, {}
    for key, char in pairs(data.chars) do
        local small = {}
        for field, value in pairs(char) do small[field] = value end
        for _, where in ipairs(Data.LOCATIONS) do
            if type(char[where]) == "table" then small[where] = packList(char[where]) or char[where] end
        end
        small.professions = {}
        for name, prof in pairs(type(char.professions) == "table" and char.professions or {}) do
            local copied, known, rest = {}, {}, {}
            for field, value in pairs(prof) do copied[field] = value end
            for id, recipe in pairs(type(prof.recipes) == "table" and prof.recipes or {}) do
                local text = packRecipe(id, recipe)
                if text and (shared[id] == nil or shared[id] == text) then
                    shared[id], known[id] = text, 1
                else
                    rest[id] = recipe
                end
            end
            copied.known = next(known) and packList(known) or nil
            copied.recipes = next(rest) and rest or nil
            small.professions[name] = copied
        end
        chars[key] = small
    end
    return chars, shared
end

-- Puts a format 2 payload back into the shape the saved data has.
local function expand(value)
    local shared = type(value.recipes) == "table" and value.recipes or {}
    value.craftableBy = {}
    for key, char in pairs(value.chars) do
        if type(char) == "table" then
            for _, where in ipairs(Data.LOCATIONS) do
                if type(char[where]) == "string" then char[where] = unpackList(char[where]) end
            end
            for name, prof in pairs(type(char.professions) == "table" and char.professions or {}) do
                if type(prof) == "table" then
                    prof.recipes = type(prof.recipes) == "table" and prof.recipes or {}
                    for id in pairs(type(prof.known) == "string" and unpackList(prof.known) or {}) do
                        prof.recipes[id] = unpackRecipe(id, shared[id])
                    end
                    prof.known = nil
                    for _, recipe in pairs(prof.recipes) do
                        if type(recipe) == "table" and type(recipe.itemID) == "number" then
                            recipe.icon = recipe.icon or select(2, Data.ItemMeta(recipe.itemID))
                            Data.Table(value.craftableBy, recipe.itemID)[key] = name
                        end
                    end
                end
            end
        end
    end
    value.recipes = nil
    return value
end

-- The string for every recorded character, or nil and a message.
function Share.Export(data)
    local codec = engine.ProfileShare
    if not data or not codec then return nil, "AuroAlts has no saved data yet." end
    if not next(data.chars) then return nil, "No characters are recorded yet." end
    local ok, text = pcall(function()
        local chars, recipes = compact(data)
        return codec.Encode(codec.Serialize({ kind = KIND, format = FORMAT, addon = "AuroUI", exported = time(),
            chars = chars, recipes = recipes, hidden = data.hidden }))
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
    if value.format >= 2 then expand(value) end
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
    -- Item names aren't in the string: note the ones this client knows and ask
    -- it to load the rest.
    for key in pairs(incoming.chars) do
        local char = alts.data.chars[key]
        for _, where in ipairs(char and Data.LOCATIONS or {}) do
            for itemID in pairs(char[where]) do
                if not alts.data.items[itemID] then Data.Remember(itemID) end
            end
        end
    end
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

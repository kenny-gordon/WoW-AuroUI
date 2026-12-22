-- Profile strings: a whole profile (the engine's settings and every module's)
-- becomes a code to paste into chat, a forum or Discord, and is
-- imported back as a new profile. The
-- serializer is data only (no loadstring), with bounded depth, size and value
-- count, and only plain values. AuroUI adds LibDeflate compression.
--
-- Format: !AURO1!<checksum>!<LibDeflate print-safe text>. The checksum covers
-- the serialized payload, so a truncated or edited paste is refused.
local addonName, engine = ...

local Share = {}
engine.ProfileShare = Share

local PREFIX = "!AURO1!"
-- MAX_TEXT bounds what is decompressed: deflate expands at most ~1000:1, and a
-- real profile is a few kilobytes of text.
local MAX_DEPTH, MAX_NODES, MAX_TEXT, MAX_PAYLOAD = 32, 200000, 256 * 1024, 4 * 1024 * 1024
Share.PREFIX, Share.FORMAT = PREFIX, 1

-- Serializer -----------------------------------------------------------------------
-- T<key value ...>E tables, S<length>:<bytes> strings, N<number>; numbers, B1/B0
-- booleans. Keys are sorted, so the same profile always exports the same text.

local function keyOrder(a, b)
    local ta, tb = type(a), type(b)
    if ta ~= tb then return ta == "number" end
    return a < b
end

local function write(out, value, depth)
    local kind = type(value)
    if kind == "string" then
        out[#out + 1] = "S" .. #value .. ":" .. value
    elseif kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then
            error("the profile holds a number that is not finite", 0)
        end
        out[#out + 1] = "N" .. string.format("%.17g", value) .. ";"
    elseif kind == "boolean" then
        out[#out + 1] = value and "B1" or "B0"
    elseif kind == "table" then
        if depth >= MAX_DEPTH then error("the profile is nested too deeply", 0) end
        local keys = {}
        for key, item in pairs(value) do
            local keyKind, itemKind = type(key), type(item)
            -- Functions, frames and other runtime values are not settings.
            if (keyKind == "string" or keyKind == "number")
                and (itemKind == "string" or itemKind == "number" or itemKind == "boolean" or itemKind == "table") then
                keys[#keys + 1] = key
            end
        end
        table.sort(keys, keyOrder)
        out[#out + 1] = "T"
        for _, key in ipairs(keys) do
            write(out, key, depth + 1)
            write(out, value[key], depth + 1)
        end
        out[#out + 1] = "E"
    else
        error("the profile holds a " .. kind .. " value", 0)
    end
end

function Share.Serialize(value)
    local out = {}
    write(out, value, 0)
    return table.concat(out)
end

-- Returns the value, or nil and a reason. Never runs the text.
function Share.Deserialize(text)
    if type(text) ~= "string" then return nil, "not text" end
    local pos, length, nodes = 1, #text, 0
    local read
    local function fail(reason) error({ reason = reason }, 0) end
    function read(depth)
        nodes = nodes + 1
        if nodes > MAX_NODES then fail("too many values") end
        local tag = text:sub(pos, pos)
        pos = pos + 1
        if tag == "S" then
            local colon = text:find(":", pos, true)
            local size = colon and tonumber(text:sub(pos, colon - 1))
            if not size or size < 0 or size % 1 ~= 0 or colon + size > length then fail("broken text value") end
            local value = text:sub(colon + 1, colon + size)
            pos = colon + size + 1
            return value
        elseif tag == "N" then
            local semi = text:find(";", pos, true)
            local value = semi and tonumber(text:sub(pos, semi - 1))
            if not value or value ~= value or value == math.huge or value == -math.huge then fail("broken number") end
            pos = semi + 1
            return value
        elseif tag == "B" then
            local flag = text:sub(pos, pos)
            pos = pos + 1
            if flag == "1" then return true elseif flag == "0" then return false end
            fail("broken true/false value")
        elseif tag == "T" then
            if depth >= MAX_DEPTH then fail("nested too deeply") end
            local result = {}
            while true do
                if pos > length then fail("text ends inside a table") end
                if text:sub(pos, pos) == "E" then
                    pos = pos + 1
                    return result
                end
                local key = read(depth + 1)
                if type(key) ~= "string" and type(key) ~= "number" then fail("invalid key") end
                result[key] = read(depth + 1)
            end
        end
        fail("unexpected data")
    end
    local ok, value = pcall(read, 0)
    if not ok then return nil, type(value) == "table" and value.reason or tostring(value) end
    if pos <= length then return nil, "unexpected text after the profile" end
    return value
end

-- Adler-32 style checksum, so truncated or edited pastes are refused.
function Share.Checksum(data)
    local a, b = 1, 0
    for i = 1, #data do
        a = (a + data:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return string.format("%04x%04x", b, a)
end

local function deflate()
    return LibStub and LibStub("LibDeflate", true)
end

-- prefix: PREFIX by default; the report code (Report.lua) uses its own.
function Share.Encode(payload, prefix)
    local lib = deflate()
    assert(lib, "LibDeflate is missing. Reinstall AuroEngine.")
    return (prefix or PREFIX) .. Share.Checksum(payload) .. "!" .. lib:EncodeForPrint(lib:CompressDeflate(payload, { level = 9 }))
end

-- Returns the payload, or nil and a message for the player. what names the
-- string in those messages ("AuroUI profile string" by default); prefix is
-- PREFIX by default (the report code, Report.lua, has its own).
function Share.Decode(text, what, prefix)
    what, prefix = what or "AuroUI profile string", prefix or PREFIX
    local short = what:gsub("^AuroUI ", "")
    if type(text) ~= "string" then return nil, "Paste an " .. what .. "." end
    text = text:gsub("%s", "")
    if text == "" then return nil, "Paste an " .. what .. "." end
    if #text > MAX_TEXT then return nil, "The " .. short .. " is too large." end
    if text:sub(1, #prefix) ~= prefix then
        return nil, "This is not an " .. what .. " (it starts with " .. prefix .. ")."
    end
    local checksum, body = text:sub(#prefix + 1):match("^(%x%x%x%x%x%x%x%x)!(.+)$")
    local lib = deflate()
    if not lib then return nil, "LibDeflate is missing. Reinstall AuroEngine." end
    local compressed = body and lib:DecodeForPrint(body)
    local payload = compressed and lib:DecompressDeflate(compressed)
    if not payload or #payload > MAX_PAYLOAD then return nil, "The " .. short .. " is incomplete or damaged." end
    if Share.Checksum(payload) ~= checksum:lower() then
        return nil, "The " .. short .. " is incomplete or was changed after export."
    end
    return payload
end

-- Profiles -------------------------------------------------------------------------

local function copyTable(value, depth)
    if type(value) ~= "table" then return value end
    depth = depth or 0
    assert(depth < MAX_DEPTH, "AuroEngine: profile nested too deeply.")
    local result = {}
    for key, item in pairs(value) do result[key] = copyTable(item, depth + 1) end
    return result
end

local function validName(name)
    return type(name) == "string" and name ~= "" and #name <= 50
        and not name:find("[%c|]") and name:match("^%s*(.-)%s*$") == name
end

local function uniqueName(base)
    base = (base:gsub("[%c|]", ""):match("^%s*(.-)%s*$") or ""):sub(1, 40)
    if base == "" then base = "Imported" end
    if not engine:ProfileExists(base) then return base end
    for i = 2, 99 do
        local candidate = base .. " (" .. i .. ")"
        if not engine:ProfileExists(candidate) then return candidate end
    end
end

-- Takes out of a copied profile what equals the defaults, in place. AceDB fills
-- the defaults into the profile in use and removes them only at logout.
local function dropDefaults(data, defaults)
    for key, default in pairs(type(defaults) == "table" and defaults or {}) do
        local value = data[key]
        if type(value) == "table" and type(default) == "table" then
            dropDefaults(value, default)
            if next(value) == nil then data[key] = nil end
        elseif value ~= nil and value == default then
            data[key] = nil
        end
    end
    return data
end

-- The engine's and each module's saved values for one profile: what the
-- player changed (plus values a module wrote).
local function collect(name)
    local saved = engine.db
    local ace = engine.ace
    local data = { engine = dropDefaults(copyTable(saved.profiles and saved.profiles[name] or {}),
        ace and ace.defaults and ace.defaults.profile), modules = {} }
    for module, namespace in pairs(saved.namespaces or {}) do
        local profile = type(namespace) == "table" and type(namespace.profiles) == "table" and namespace.profiles[name]
        if type(profile) == "table" then
            local store = ace and ace:GetNamespace(module, true)
            local changed = dropDefaults(copyTable(profile), store and store.defaults and store.defaults.profile)
            if next(changed) ~= nil then data.modules[module] = changed end
        end
    end
    return data
end
Share.Collect = collect

-- Exports a profile (the active one by default) as a profile string.
function engine:ExportProfile(name)
    if not self.ace then return nil, "AuroUI settings are not available." end
    name = name or self.profileName
    if not self:ProfileExists(name) then return nil, "No profile named " .. tostring(name) .. "." end
    local ok, text = pcall(function()
        return Share.Encode(Share.Serialize({ kind = "profile", format = Share.FORMAT, addon = "AuroUI",
            name = name, data = collect(name) }))
    end)
    if not ok then return nil, "This profile cannot be exported: " .. tostring(text) .. "." end
    self.Log:Action(addonName, "profile.export", "Profile exported as text.")
    return text
end

-- Reads a profile string without saving anything. Returns name, data or nil
-- and a message.
function engine:ReadProfileString(text)
    local payload, problem = Share.Decode(text)
    if not payload then return nil, problem end
    local value, reason = Share.Deserialize(payload)
    if type(value) ~= "table" or value.kind ~= "profile" or type(value.data) ~= "table" then
        return nil, "The profile string could not be read" .. (reason and (": " .. reason) or "") .. "."
    end
    if type(value.format) ~= "number" or value.format > Share.FORMAT then
        return nil, "This profile was exported by a newer AuroUI. Update AuroUI, then import it again."
    end
    local data = value.data
    if (data.engine ~= nil and type(data.engine) ~= "table") or type(data.modules or {}) ~= "table" then
        return nil, "The profile string holds settings this version does not recognize."
    end
    for module, profile in pairs(data.modules or {}) do
        if type(module) ~= "string" or not module:match("^[%w_]+$") or #module > 64 or type(profile) ~= "table" then
            return nil, "The profile string holds settings this version does not recognize."
        end
    end
    return type(value.name) == "string" and value.name or "Imported", data
end

-- Imports a profile string as a new profile; existing profiles are never
-- overwritten. Returns the new profile's name, or nil and a message. The
-- profile is not switched to; settings from a newer module version are
-- refused when the profile is used, as for any saved profile.
function engine:ImportProfile(text, name)
    if not self.ace then return nil, "AuroUI settings are not available." end
    local sourceName, data = self:ReadProfileString(text)
    if not sourceName then return nil, data end
    name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
    if name ~= "" then
        if not validName(name) then return nil, "Profile names are 1-50 characters, without | or extra spaces." end
        if self:ProfileExists(name) then return nil, "A profile named " .. name .. " already exists." end
    else
        name = uniqueName(sourceName)
        if not name then return nil, "Too many profiles share that name; give this one a name." end
    end
    local saved = self.db
    saved.profiles = saved.profiles or {}
    saved.profiles[name] = copyTable(data.engine or {})
    saved.namespaces = saved.namespaces or {}
    for module, profile in pairs(data.modules or {}) do
        local namespace = saved.namespaces[module]
        if type(namespace) ~= "table" then
            namespace = {}
            saved.namespaces[module] = namespace
        end
        namespace.profiles = type(namespace.profiles) == "table" and namespace.profiles or {}
        namespace.profiles[name] = copyTable(profile)
    end
    self.ace.global.profiles[name] = true
    self.Log:Action(addonName, "profile.import", "Profile imported from text as " .. name .. ".")
    self:RefreshOptions()
    return name
end

-- Windows ----------------------------------------------------------------------------

function engine:ShowProfileExport(name)
    local text, problem = self:ExportProfile(name)
    if not text then
        print("AuroUI: " .. problem)
        self.UI.ShowShareProblem("Export profile", problem)
        return nil, problem
    end
    return self.UI.ShowShare("export", { title = "Export profile: " .. (name or self.profileName),
        note = "Press Ctrl+C to copy, then paste it anywhere. Importing it never changes an existing profile.",
        text = text, code = true })
end

function engine:ShowProfileImport()
    return self.UI.ShowShare("import", { title = "Import profile",
        note = "Paste an AuroUI profile string (Ctrl+V). It becomes a new profile; choose it under Active profile.",
        onImport = function(text, name)
            local imported, problem = engine:ImportProfile(text, name)
            if not imported then return false, problem end
            return true, "Imported as " .. imported .. "."
        end })
end

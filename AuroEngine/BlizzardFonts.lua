-- Blizzard's shared fonts in the suite font (ENG-92). Opt-in on the
-- Appearance page. Only Blizzard's shared Font objects change (SetFont on
-- each, keeping its size and flags); no frame is touched. Each object's own
-- font is recorded before its first change and given back when the option
-- goes off, unless something else changed it since. Changes wait for combat
-- to end.
local _, engine = ...

local BlizzardFonts = {}
engine.BlizzardFonts = BlizzardFonts

BlizzardFonts.PREFIXES = { "GameFont", "SystemFont", "NumberFont", "ChatFont", "QuestFont", "NamePlateFont" }

local originals = {} -- name -> { path, size, flags } before AuroUI's first change
local applied = {}   -- name -> the path AuroUI set

local function samePath(a, b)
    if type(a) ~= "string" or type(b) ~= "string" then return false end
    return a:gsub("/", "\\"):lower() == b:gsub("/", "\\"):lower()
end

local function shared(name)
    for _, prefix in ipairs(BlizzardFonts.PREFIXES) do
        if name:sub(1, #prefix) == prefix then return true end
    end
    return false
end

local function isFont(value)
    if type(value) ~= "table" or type(value.GetObjectType) ~= "function"
        or type(value.GetFont) ~= "function" or type(value.SetFont) ~= "function" then
        return false
    end
    local ok, kind = pcall(value.GetObjectType, value)
    return ok and kind == "Font"
end

-- The current font of object, or nil when it cannot be read.
local function fontOf(object)
    local ok, path, size, flags = pcall(object.GetFont, object)
    if not ok or engine.IsSecret(path) or engine.IsSecret(size) or engine.IsSecret(flags) then return nil end
    if type(path) ~= "string" or type(size) ~= "number" then return nil end
    return path, size, flags
end

function BlizzardFonts:IsEnabled()
    return engine.settings ~= nil and engine.settings.blizzardFonts == true
end

-- The names of Blizzard's shared Font objects, sorted.
function BlizzardFonts:Objects()
    local names = {}
    for name, value in pairs(_G) do
        if type(name) == "string" and shared(name) and isFont(value) then names[#names + 1] = name end
    end
    table.sort(names)
    return names
end

-- How many shared fonts AuroUI has changed.
function BlizzardFonts:Count()
    local count = 0
    for _ in pairs(applied) do count = count + 1 end
    return count
end

local function restore()
    for name, path in pairs(applied) do
        local object, original = _G[name], originals[name]
        if isFont(object) and samePath(fontOf(object), path) then
            pcall(object.SetFont, object, original[1], original[2], original[3])
        end
        applied[name] = nil
    end
end

local function apply()
    if not BlizzardFonts:IsEnabled() then
        restore()
        return
    end
    local path = engine.Media:GetFont()
    for _, name in ipairs(BlizzardFonts:Objects()) do
        local object = _G[name]
        local current, size, flags = fontOf(object)
        if current then
            if applied[name] and not samePath(current, applied[name]) then
                -- Something else changed it since: it is theirs now.
                applied[name], originals[name] = nil, nil
            else
                originals[name] = originals[name] or { current, size, flags }
                local original = originals[name]
                if pcall(object.SetFont, object, path, original[2], original[3]) then applied[name] = path end
            end
        end
    end
end

-- Applies the option now, or after combat. Returns false when it waits.
function BlizzardFonts:Apply()
    if not self:IsEnabled() and not next(applied) then return true end
    return engine:WhenSafe("AuroEngine:blizzardFonts", apply)
end

function BlizzardFonts:SetEnabled(value)
    if not engine.settings then return nil, "Settings are not initialized." end
    engine.settings.blizzardFonts = value and true or false
    self:Apply()
    return true
end

engine:On("MediaChanged", function() BlizzardFonts:Apply() end)
engine:On("AppearanceChanged", function(owner) if owner == nil then BlizzardFonts:Apply() end end)
engine:On("ProfileChanged", function() BlizzardFonts:Apply() end)

function engine:BuildBlizzardFontSettings()
    return {
        { type = "header", label = "Blizzard fonts" },
        { type = "toggle", label = "Use the AuroUI font in Blizzard's interface",
          description = "Blizzard's shared fonts (game text, numbers, chat, quests and nameplates) use the font "
              .. "chosen above, at their own sizes. Off gives each its own font back. Changes wait for combat to end.",
          get = function() return BlizzardFonts:IsEnabled() end,
          set = function(value) assert(BlizzardFonts:SetEnabled(value)) end },
    }
end

-- Settings organisation, read from each module's source: the section names
-- and their order follow the rules below, so every module page reads the
-- same way.
--   * General comes first.
--   * The module's own sections follow, named for what they hold.
--   * The shared sections come last, in this order: Text, Colors, Size and
--     layout, Visibility, Blizzard settings, Advanced.
--   * Appearance and Reset are the engine's: a module never declares them.
--   * No vague or retired names, and no name used twice.
--   * A greyed-out setting names the setting to turn on by its label.
-- Headers built from a variable are not seen here; keep section names literal.
local ADDONS = { "AuroAlts", "AuroBags", "AuroBars", "AuroChat", "AuroClick", "AuroFrames", "AuroMaps", "AuroMeter",
    "AuroPanel", "AuroPlates", "AuroTips", "AuroFishing", "AuroGuild", "AuroNavigation" }

-- Modules not yet brought in line (milestone T, W8). Remove each as it is done.
local PENDING = {}

local SHARED = { "Text", "Colors", "Size and layout", "Visibility", "Blizzard settings", "Advanced" }
local ENGINE = { Appearance = true, Reset = true }
local RETIRED = { Look = "Text", Layout = "Size and layout", Size = "Size and layout", Placement = "Size and layout",
    Fading = "Visibility", Combat = "Visibility", Frames = "a name for what it holds", Misc = "a real name",
    Other = "a real name", Options = "a real name", Settings = "a real name", Display = "a real name" }

local rank = {}
for index, name in ipairs(SHARED) do rank[name] = index end

local function read(path)
    local file = io.open(path, "rb")
    if not file then return nil end
    local text = file:read("*a")
    file:close()
    return text
end

-- The module's Lua files in TOC order, and the literal header labels in them.
local function headers(addon)
    local toc = assert(read(addon .. "/" .. addon .. ".toc"), addon .. ": no TOC")
    local list = {}
    for line in toc:gmatch("[^\r\n]+") do
        local file = line:match("^%s*([^#%s][^\r\n]-%.lua)%s*$")
        if file then
            local source = assert(read(addon .. "/" .. file:gsub("\\", "/")), addon .. ": missing " .. file)
            for label in source:gmatch('type = "header", label = "([^"]+)"') do list[#list + 1] = label end
        end
    end
    return list
end

local function check(addon, list)
    local problems = {}
    local function problem(text) problems[#problems + 1] = addon .. ": " .. text end
    if list[1] ~= "General" then problem("the first section is " .. tostring(list[1]) .. ", not General") end
    local seen, lastShared = {}, 0
    for _, label in ipairs(list) do
        if seen[label] then problem("two sections are called " .. label) end
        seen[label] = true
        if ENGINE[label] then
            problem(label .. " is added by the engine; remove it")
        elseif RETIRED[label] then
            problem(label .. " is not a section name; use " .. RETIRED[label])
        elseif rank[label] then
            if rank[label] < lastShared then problem(label .. " comes before " .. SHARED[lastShared]) end
            lastShared = rank[label]
        elseif lastShared > 0 and label ~= "General" then
            problem(label .. " follows the shared sections; module sections come first")
        end
    end
    return problems
end

-- The checker itself.
assert(#check("T", { "General", "Units", "Text", "Size and layout", "Visibility" }) == 0)
assert(#check("T", { "Units", "General" }) == 1)
assert(#check("T", { "General", "Size and layout", "Text" }) == 1)
assert(#check("T", { "General", "Text", "Units" }) == 1)
assert(#check("T", { "General", "Look", "Reset" }) == 2)
assert(#check("T", { "General", "Units", "Units" }) == 1)

local failures, checked = {}, 0
for _, addon in ipairs(ADDONS) do
    local problems = check(addon, headers(addon))
    if PENDING[addon] then
        if #problems == 0 then failures[#failures + 1] = addon .. ": follows the rules; remove it from PENDING" end
    else
        checked = checked + 1
        for _, text in ipairs(problems) do failures[#failures + 1] = text end
    end
end
-- A greyed-out setting says what to turn on: "Turn on X first." must name a
-- label of the same page (or two, joined by "or" or "and"), so the player can find it.
local function labels(source)
    local found = {}
    for label in source:gmatch('label = "([^"]+)"') do found[label] = true end
    -- Labels given to a file's own helpers: toggle("key", "Label", ...).
    for label in source:gmatch('[%w_]+%("[%w_%.]+", "([^"]+)"') do found[label] = true end
    return found
end
for _, addon in ipairs(ADDONS) do
    local source = assert(read(addon .. "/Core.lua"))
    local known = labels(source)
    for reason in source:gmatch('"Turn on ([^"]-) first%."') do
        -- "a name-only option", "one of the fade options above": described, not named.
        if not (known[reason] or reason:find("^%l")) then
            local first, second = reason:match("^(.-) or (.+)$")
            if not first then first, second = reason:match("^(.-) and (.+)$") end
            local named = first and known[first] and (known[second] or known[(first:gsub("%S+$", second))])
            if not named then failures[#failures + 1] = addon .. ": no setting is called " .. reason end
        end
    end
end
assert(#failures == 0, "\n" .. table.concat(failures, "\n"))
print("AuroUI menus: section names, order and reasons passed (" .. checked .. " of " .. #ADDONS .. " modules checked)")

-- The docs players and contributors read must match the code:
--   * every `/auro ...` command names an engine command or a module command,
--     and a module's subcommand appears in that module's code;
--   * `/auro enable|disable|reset|allow X` names a module (name, title or command);
--   * quoted file names (`Name.lua`, `dev/tests/x.lua`) exist;
--   * quoted `AuroEngine.X` / `AuroEngine:X` names exist in AuroEngine;
--   * the Status page's in-game table matches the ticks in InGameChecks.md;
--   * CHANGELOG.md's top section is the TOCs' version, and the README and
--     Status page name its latest dated release.
local DOCS = { "README.md", "CONTRIBUTING.md", "CHANGELOG.md", "Docs/UserGuide.md", "Docs/ModuleAPI.md",
    "Docs/Status.md", "Docs/Licenses.md", "Docs/InGameChecks.md", "Docs/TestSession.md", "Docs/ReleaseTest.md",
    "Docs/Brand.md" }
local ADDONS = { "AuroEngine", "AuroFrames", "AuroBars", "AuroTips", "AuroClick", "AuroMaps", "AuroPanel",
    "AuroChat", "AuroBags", "AuroPlates", "AuroMeter", "AuroAlts", "AuroFishing", "AuroGuild", "AuroNavigation" }
-- Engine commands that take a module.
local TAKES_MODULE = { enable = true, disable = true, reset = true, allow = true }

local function read(path)
    local handle = io.open(path, "rb")
    if not handle then return nil end
    local text = handle:read("*a")
    handle:close()
    return text
end

local list = assert(io.popen("git ls-files"), "git is needed to list the tracked files")
local tracked, names = {}, {}
for path in list:lines() do
    tracked[path] = true
    names[path:match("[^/]+$")] = true
end
list:close()
assert(next(tracked), "git listed no files; run this from the repository")

local function addonCode(addon)
    local parts = {}
    for path in pairs(tracked) do
        if path:sub(1, #addon + 1) == addon .. "/" and path:match("%.lua$") then
            parts[#parts + 1] = read(path) or ""
        end
    end
    return table.concat(parts, "\n")
end

-- Engine commands, from the reserved list in Modules.lua.
local modulesText = assert(read("AuroEngine/Modules.lua"))
local reservedBlock = assert(modulesText:match("local reserved = (%b{})"), "Modules.lua: reserved list not found")
local engineCommands = {}
for word in reservedBlock:gmatch("([%a_]+) = true") do engineCommands[word] = true end
assert(engineCommands.probe and engineCommands.report, "reserved list parse failed")

-- Module commands and the words that name a module.
local moduleByCommand, moduleWords, code = {}, {}, {}
for _, addon in ipairs(ADDONS) do
    code[addon] = addonCode(addon)
    moduleWords[addon:lower()] = true
    local core = read(addon .. "/Core.lua") or ""
    local command = core:match("\n%s*command = \"([%w_]+)\"")
    local title = core:match("\n%s*title = \"([^\"]+)\"")
    if command then
        moduleByCommand[command] = addon
        moduleWords[command] = true
    end
    if title then moduleWords[title:lower()] = true end
end
assert(moduleByCommand.frames == "AuroFrames" and moduleByCommand.bars == "AuroBars", "module commands not found")

local engineCode = code.AuroEngine
local problems = {}
local function problem(doc, line, message)
    problems[#problems + 1] = doc .. ":" .. line .. ": " .. message
end

local function checkCommand(doc, number, words)
    local first, second = words[1], words[2]
    if not first or first:match("^<") then return end
    -- `enable\|disable` in a table cell: check each.
    if first:find("/", 1, true) then
        for alternative in first:gmatch("[^/]+") do checkCommand(doc, number, { alternative, second }) end
        return
    end
    if engineCommands[first] then
        local all = (first == "enable" or first == "disable") and second == "all"
        if TAKES_MODULE[first] and second and not second:match("^<") and not all
            and not moduleWords[second:lower()] then
            problem(doc, number, "/auro " .. first .. " " .. second .. ": no module is called " .. second)
        end
    elseif moduleByCommand[first] then
        if second and second:match("^[%a]+$") and not engineCommands[second] then
            local addon = moduleByCommand[first]
            if not code[addon]:find("\"" .. second .. "\"", 1, true) then
                problem(doc, number, "/auro " .. first .. " " .. second .. ": " .. addon .. " has no \"" .. second .. "\"")
            end
        end
    else
        problem(doc, number, "/auro " .. first .. ": not an engine or module command")
    end
end

local function checkFile(doc, number, name)
    name = name:gsub("\\", "/")
    if name:find("[<*]") or name:find("^WTF/") then return end
    if name:find("/", 1, true) then
        if not tracked[name] then problem(doc, number, name .. ": no such file") end
    elseif not names[name] then
        problem(doc, number, name .. ": no such file")
    end
end

local function checkApi(doc, number, member)
    if not (engineCode:find("engine[.:]" .. member .. "[^%w_]")
        or engineCode:find("\n" .. member .. " = ") or engineCode:find("local " .. member .. " = ")) then
        problem(doc, number, "AuroEngine " .. member .. ": not found in AuroEngine")
    end
end

local commandCount, fileCount, apiCount = 0, 0, 0
for _, doc in ipairs(DOCS) do
    local text = assert(read(doc), doc .. " is missing")
    local number = 0
    for raw in (text .. "\n"):gmatch("([^\n]*)\n") do
        number = number + 1
        local line = raw:gsub("\r$", ""):gsub("(%a)\\|(%a)", "%1/%2")
        -- A command may wrap onto the next line; the first two words are enough.
        for rest in line:gmatch("/auro([^`|%)\"]*)") do
            if rest == "" or rest:match("^%s") then
                local words = {}
                for word in rest:gmatch("[^%s,.;:]+") do
                    words[#words + 1] = word
                    if #words == 2 then break end
                end
                checkCommand(doc, number, words)
                commandCount = commandCount + 1
            end
        end
        for quoted in line:gmatch("`([^`]+)`") do
            for name in quoted:gmatch("[%w_%-/\\<>%*]+%.[lt][uo][ac]") do
                if name:match("%.lua$") or name:match("%.toc$") then
                    checkFile(doc, number, name)
                    fileCount = fileCount + 1
                end
            end
            for member in quoted:gmatch("AuroEngine[.:]([%a_][%w_]*)") do
                if member ~= "lua" and member ~= "toc" then
                    checkApi(doc, number, member)
                    apiCount = apiCount + 1
                end
            end
        end
    end
end

-- The Status page's table: ticked and total checks per module, counted from
-- InGameChecks.md's sections (M5* and F are AuroFrames, and so on).
local SECTION_MODULE = { M6 = "AuroTips", M7 = "AuroBars", M = "AuroBars", M2 = "AuroBars", M8 = "AuroClick",
    M9 = "AuroMaps", M10 = "AuroPanel", M11 = "AuroChat", M12 = "AuroBags", M13 = "AuroPlates", M14 = "AuroMeter",
    M15 = "AuroAlts", M16 = "AuroGuild", M17 = "AuroFishing", M19 = "AuroNavigation", F = "AuroFrames" }
local ticked, total, section = {}, {}, "AuroEngine and suite-wide"
for line in (read("Docs/InGameChecks.md") .. "\n"):gmatch("([^\n]*)\n") do
    local id = line:match("^## ([%w]+)")
    if id then
        section = SECTION_MODULE[id] or (id:match("^M5") and "AuroFrames") or "AuroEngine and suite-wide"
    end
    local box = line:match("^%s*%- %[([ xX])%]")
    if box then
        total[section] = (total[section] or 0) + 1
        if box ~= " " then ticked[section] = (ticked[section] or 0) + 1 end
    end
end
local status = read("Docs/Status.md")
for name, count in pairs(total) do
    local row = "| " .. name .. " | " .. (ticked[name] or 0) .. " of " .. count .. " |"
    if not status:find(row, 1, true) then
        problems[#problems + 1] = "Docs/Status.md: the table should say " .. row
    end
end

-- The changelog's top section is the version being built: the TOCs' version,
-- "(unreleased)" while it ends in -dev. The first dated section is the latest
-- release, and the README and Status page must name it.
local toc = assert(read("AuroEngine/AuroEngine.toc"), "AuroEngine.toc is missing")
local tocVersion = assert(toc:match("## Version:%s*([^\r\n]-)%s*\r?\n"), "AuroEngine.toc has no ## Version")
local changelog = read("CHANGELOG.md") or ""
local topVersion, topNote = changelog:match("\n## (%d+%.%d+%.%d+) %(([^)]+)%)")
local building, dev = tocVersion:match("^(.-)(%-dev)$")
if not topVersion then
    problems[#problems + 1] = "CHANGELOG.md: no \"## X.Y.Z (date or unreleased)\" section"
elseif topVersion ~= (building or tocVersion) then
    problems[#problems + 1] = "CHANGELOG.md: the top section is " .. topVersion .. " but the TOCs say " .. tocVersion
elseif dev and topNote ~= "unreleased" then
    problems[#problems + 1] = "CHANGELOG.md: " .. topVersion .. " is still -dev, so its section should say (unreleased)"
end
local latest = changelog:match("\n## (%d+%.%d+%.%d+) %(%d%d%d%d%-%d%d%-%d%d%)")
if latest then
    if not (read("README.md") or ""):find("latest release " .. latest .. ")", 1, true) then
        problems[#problems + 1] = "README.md: the status line should say (latest release " .. latest .. ")"
    end
    if not status:find("The latest release is **" .. latest .. "**", 1, true) then
        problems[#problems + 1] = "Docs/Status.md: should say The latest release is **" .. latest .. "**"
    end
end

table.sort(problems)
assert(#problems == 0, "docs out of step with the code:\n  " .. table.concat(problems, "\n  "))
print("Docs: " .. commandCount .. " commands, " .. fileCount .. " file names and " .. apiCount
    .. " AuroEngine names checked in " .. #DOCS .. " docs")

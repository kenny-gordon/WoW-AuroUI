-- Decodes an AuroUI report code (/auro report code in game) into readable
-- text: the client and AuroUI build, the modules, the self-checks AuroUI
-- recorded while it was played, the in-game checks those results prove, and
-- AuroUI's recent problems.
--
-- Run from the repository root:
--   <lua> dev/tools/report.lua code.txt          (or pipe the code in)
--   <lua> dev/tools/report.lua --settings code.txt   also prints the settings
--
-- The checks a self-check proves are listed in dev/tools/report-checks.lua.

local showSettings, path = false, nil
for _, argument in ipairs(arg or {}) do
    if argument == "--settings" then showSettings = true else path = argument end
end

local text
if path then
    local file = assert(io.open(path, "rb"))
    text = file:read("*a")
    file:close()
else
    text = io.read("*a")
end

-- The game's code, outside the game: LibDeflate through a tiny LibStub, and
-- ProfileShare.lua's decoder.
LibStub = nil
local deflate = dofile("AuroEngine/Libs/LibDeflate/LibDeflate.lua")
LibStub = setmetatable({}, { __call = function(_, name) return name == "LibDeflate" and deflate or nil end })
local engine = {}
assert(loadfile("AuroEngine/ProfileShare.lua"))("AuroEngine", engine)
local Share = engine.ProfileShare
local PREFIX = assert(io.open("AuroEngine/Report.lua")):read("*a"):match('PREFIX = "([^"]+)"')

-- Accept the code inside other text (a chat message, a code block). The game
-- shows it in lines of 48 characters (CODE_LINE in AuroEngine/Dialogs.lua), so
-- it goes on for as long as the lines are full.
local _, stop, code = text:find("(" .. PREFIX:gsub("%p", "%%%0") .. "[%w%!%(%)]+)")
local line = code
while line and #line == 48 do
    local _, last, more = text:find("^%s+([%w%(%)]+)", stop + 1)
    if more then code, stop = code .. more, last end
    line = more
end
if not code then
    io.stderr:write("No AuroUI report code (starting " .. PREFIX .. ") found.\n")
    os.exit(1)
end
local payload, problem = Share.Decode(code, "AuroUI report code", PREFIX)
if not payload then
    io.stderr:write(problem .. "\n")
    os.exit(1)
end
local report, reason = Share.Deserialize(payload)
if type(report) ~= "table" or report.kind ~= "report" then
    io.stderr:write("The code could not be read: " .. tostring(reason) .. "\n")
    os.exit(1)
end

local function say(line) print(line or "") end
local function stamp(seconds)
    return type(seconds) == "number" and seconds > 0 and os.date("!%Y-%m-%d %H:%M UTC", seconds) or "unknown"
end
local function sorted(map)
    local keys = {}
    for key in pairs(map or {}) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    return keys
end
local function where(entry)
    local words = {}
    for _, word in ipairs({ "solo", "party", "raid", "world", "instance", "combat" }) do
        if entry.at and entry.at[word] then words[#words + 1] = word end
    end
    return table.concat(words, ",")
end

local client = report.client or {}
say("AuroUI " .. tostring(report.version) .. " (API " .. tostring(report.api) .. "), report format "
    .. tostring(report.format))
say("Client " .. tostring(client.version) .. " build " .. tostring(client.build) .. ", interface "
    .. tostring(client.interface))
say("Made " .. stamp(report.made) .. ", session " .. tostring(report.session) .. ", profile "
    .. tostring(report.profile) .. ", layout " .. tostring(report.layout))
say("Log: capture " .. tostring(report.capture) .. ", " .. (report.kept and "kept between sessions" or "this session only")
    .. (report.debug and ", debug on" or ""))
say("Now: " .. tostring(report.now))
say()

say("== Modules ==")
for _, module in ipairs(report.modules or {}) do
    local state = module.status == "ready" and (module.active and "on" or (module.enabled and "ON IN SETTINGS, NOT RUNNING" or "off"))
        or module.status
    say(string.format("  %-16s %s%s", module.name, state, module.problem and (" (" .. module.problem .. ")") or ""))
end
for _, line in ipairs(report.moduleCheck or {}) do say("  " .. line) end
say()

-- Self-checks, failures first, then by module.
local checks = report.checks or {}
local keys = sorted(checks)
table.sort(keys, function(a, b)
    local fa, fb = checks[a].f > 0 or checks[a].w > 0, checks[b].f > 0 or checks[b].w > 0
    if fa ~= fb then return fa end
    return a < b
end)
say("== Self-checks (" .. #keys .. ") ==")
say("  pass/warn/fail  last session  where  check")
for _, key in ipairs(keys) do
    local entry = checks[key]
    say(string.format("  %4d/%d/%d  s%-4s %-24s %s%s", entry.p, entry.w, entry.f, tostring(entry.s), where(entry), key,
        entry.d and not key:find(entry.d, 1, true) and ("  <- " .. entry.d) or ""))
end
say()

-- In-game checks the self-checks prove.
local doc = {}
local file = io.open("Docs/InGameChecks.md", "r")
if file then
    for line in file:lines() do doc[#doc + 1] = line end
    file:close()
end
local function findLine(snippet)
    for number, line in ipairs(doc) do
        if line:find(snippet, 1, true) then return number, line:match("^%- %[x%]") ~= nil end
    end
end
say("== In-game checks these results prove ==")
local any = false
for _, mapping in ipairs(dofile("dev/tools/report-checks.lua")) do
    local passed, failed = true, false
    for _, key in ipairs(mapping.needs) do
        local entry = checks[key]
        if not entry or entry.p == 0 then passed = false end
        if entry and entry.f > 0 then failed = true end
    end
    if passed or failed then
        any = true
        local number, ticked = findLine(mapping.line)
        local label = failed and "[FAIL]" or (mapping.note and "[part]" or "[pass]")
        say(string.format("  %s %s line %s%s: %s", label, mapping.section, tostring(number),
            ticked and " (already ticked)" or "", mapping.line))
        if mapping.note then say("         " .. mapping.note) end
    end
end
if not any then say("  None yet.") end
say()

say("== Problems (newest first) ==")
if #(report.problems or {}) == 0 then say("  None.") end
for _, entry in ipairs(report.problems or {}) do
    say(string.format("%s [%s] %s / %s%s | session %s, client %s", stamp(entry.last), entry.level, entry.module,
        entry.event, entry.count > 1 and (" (x" .. entry.count .. ")") or "", tostring(entry.session),
        tostring(entry.client)))
    say(entry.message)
    if entry.context and entry.context ~= "" then say("While: " .. entry.context) end
    if entry.stack and entry.stack ~= "" then say(entry.stack) end
    if entry.trail then say("Steps before it:\n" .. entry.trail) end
    say()
end

say("== What ran (log actions) ==")
for _, key in ipairs(sorted(report.actions)) do
    local item = report.actions[key]
    say(string.format("  %5d  last s%-4s %s", item.count, tostring(item.session), key))
end
say()

say("== Client APIs AuroUI uses that are missing ==")
say("  " .. (#(report.missingAPIs or {}) > 0 and table.concat(report.missingAPIs, "\n  ") or "None."))
say("== Events not on this client ==")
say("  " .. (#(report.missingEvents or {}) > 0 and table.concat(report.missingEvents, "\n  ") or "None."))
say("== Other addons loaded ==")
say("  " .. (#(report.addons or {}) > 0 and table.concat(report.addons, ", ") or "None."))
say()

local function dump(value, indent)
    for _, key in ipairs(sorted(value)) do
        local item = value[key]
        if type(item) == "table" then
            say(indent .. tostring(key) .. ":")
            dump(item, indent .. "  ")
        else
            say(indent .. tostring(key) .. " = " .. tostring(item))
        end
    end
end
local settings = report.settings or {}
if showSettings then
    say("== Settings changed from the defaults ==")
    dump(settings, "  ")
else
    local names = sorted(settings.modules)
    say("== Settings ==")
    say("  Changed from the defaults in: engine" .. (#names > 0 and (", " .. table.concat(names, ", ")) or "")
        .. ". --settings prints them.")
end

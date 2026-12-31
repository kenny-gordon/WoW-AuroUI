-- dev/tools/report.lua: a report code decodes into readable text, the
-- in-game checks it maps to are in Docs/InGameChecks.md, and a damaged code
-- is refused. (The game side, AuroEngine/Report.lua, is tested in runtime.lua.)
local deflate = dofile("AuroEngine/Libs/LibDeflate/LibDeflate.lua")
LibStub = setmetatable({}, { __call = function(_, name) return name == "LibDeflate" and deflate or nil end })
local engine = {}
assert(loadfile("AuroEngine/ProfileShare.lua"))("AuroEngine", engine)
local Share = engine.ProfileShare
local PREFIX = "!AURORPT1!"

-- Every mapped check names a line that is in the checklist once.
local doc = assert(io.open("Docs/InGameChecks.md")):read("*a")
for _, mapping in ipairs(dofile("dev/tools/report-checks.lua")) do
    local first = doc:find(mapping.line, 1, true)
    assert(first, "not in Docs/InGameChecks.md: " .. mapping.line)
    assert(not doc:find(mapping.line, first + 1, true), "twice in Docs/InGameChecks.md: " .. mapping.line)
    assert(doc:sub(1, first - 1):match("%- %[[ x]%][^\n]*$"), "not the start of a check: " .. mapping.line)
    assert(#mapping.needs > 0 and mapping.section)
end

local function entry(p, f, detail)
    return { m = "AuroEngine", p = p, w = 0, f = f, first = 1, last = 2, s = 3, d = detail, at = { solo = true, world = true } }
end
local report = {
    kind = "report", format = 1, addon = "AuroUI", version = "0.2.0-dev", api = 1,
    client = { version = "1.60.1", build = "71542", interface = 16001 }, made = 1766300000, session = 3,
    capture = "error handler", kept = true, now = "out of combat, on: Bags", profile = "shared Default",
    modules = { { name = "AuroBags", status = "ready", enabled = true, active = true } },
    moduleCheck = { "[ ok ] AuroBags: Bags is running." },
    checks = { ["AuroEngine:log.kept"] = entry(2, 0), ["AuroBags:frame:Bags"] = entry(0, 1, "Bags is off screen at 2000, 0."),
        ["AuroEngine:layout.combatClosed"] = entry(1, 0) },
    problems = { { level = "error", module = "AuroBags", event = "lua.error", message = "AuroBags/Core.lua:9: boom",
        stack = "", count = 2, first = 1, last = 2, session = 3, client = "1.60.1 / 71542" } },
    actions = { ["AuroEngine / session.start"] = { count = 3, last = 2, session = 3 } },
    missingAPIs = {}, missingEvents = {}, addons = { "Questie" },
    settings = { engine = { layout = { grid = true } }, modules = { AuroBags = { scale = 1.1 } } },
}
local code = Share.Encode(Share.Serialize(report), PREFIX)
local path = os.tmpname()

local function decode(text, extra)
    local file = assert(io.open(path, "wb"))
    file:write(text)
    file:close()
    local output, exited = {}, nil
    local realPrint, realExit, realStderr = print, os.exit, io.stderr
    print = function(line) output[#output + 1] = tostring(line or "") end
    io.stderr = { write = function(_, line) output[#output + 1] = "stderr: " .. line end }
    os.exit = function(status) exited = status; error("exit", 0) end
    arg = { extra, path }
    if not extra then arg = { path } end
    local ok, err = pcall(dofile, "dev/tools/report.lua")
    print, os.exit, io.stderr = realPrint, realExit, realStderr
    assert(ok or err == "exit", err)
    return table.concat(output, "\n"), exited
end

local text, exited = decode("Here it is: " .. code .. " thanks")
assert(not exited, text)
assert(text:find("Client 1.60.1 build 71542, interface 16001", 1, true))
assert(text:find("AuroBags         on", 1, true))
assert(text:find("<- Bags is off screen at 2000, 0.", 1, true))
-- Failures come first.
assert(text:find("AuroBags:frame:Bags", 1, true) < text:find("AuroEngine:log.kept", 1, true))
assert(text:find("%[part%] M2b line %d+[ %a()]*: After `/reload`, `/auro logs` still shows"), text)
assert(not text:find("M1 line", 1, true), "a check with half its evidence was listed")
assert(text:find("AuroBags/Core.lua:9: boom", 1, true) and text:find("(x2)", 1, true))
assert(text:find("Questie", 1, true) and text:find("engine, AuroBags", 1, true))
assert(not text:find("scale = 1.1", 1, true))
assert(decode(code, "--settings"):find("scale = 1.1", 1, true))

-- Some 0.2.0-dev builds showed the code in lines of 48 characters.
local lines = code:gsub(("."):rep(48), "%0\r\n")
assert(lines ~= code and select(2, decode("Here:\n" .. lines .. "\nthat's it")) == nil, "a code in lines decodes")

local damaged, status = decode(code:sub(1, 30) .. (code:sub(31, 31) == "a" and "b" or "a") .. code:sub(32))
assert(status == 1 and damaged:find("stderr:", 1, true), damaged)
local missing
missing, status = decode("!AURO1!00000000!abc")
assert(status == 1 and missing:find("No AuroUI report code", 1, true))

-- The same report from the game's saved variables, with nothing pasted.
local function savedFile(snapshot)
    return 'AuroEngineDB = { ["profiles"] = { ["Default"] = { ["layout"] = { ["grid"] = true } } },'
        .. ' ["namespaces"] = { ["AuroBags"] = { ["profiles"] = { ["Default"] = { ["scale"] = 1.1 } } } } }\n'
        .. 'AuroEngineLog = { ["schema"] = 1, ["session"] = 7, ["client"] = "1.60.1 / 71542", ' .. snapshot
        .. ' ["checks"] = { ["AuroEngine:log.kept"] = { m = "AuroEngine", p = 2, w = 0, f = 0, first = 1, last = 2, s = 7, l = "p" },'
        .. ' ["AuroChat:line.shown CHANNEL"] = { m = "AuroChat", p = 1, w = 0, f = 2, first = 1, last = 2, s = 7, l = "p", d = "lines missing" },'
        .. ' ["AuroBags:running"] = { m = "AuroBags", p = 1, w = 0, f = 2, first = 1, last = 2, s = 7, l = "f", d = "not running" } },'
        .. ' ["entries"] = { { level = "action", module = "AuroEngine", event = "session.start", message = "x", stack = "",'
        .. ' client = "c", first = 1, last = 2, session = 7, count = 3 },'
        .. ' { level = "warn", module = "Player", event = "bug.note", message = "#1 my bags are empty", stack = "",'
        .. ' client = "c", first = 1, last = 2, session = 7, count = 1, context = "in combat", trail = "a: b" } } }\n'
end
text, exited = decode(savedFile('["snapshot"] = { version = "0.2.0-dev", profile = "shared Default",'
    .. ' client = { version = "1.60.1", build = "71542", interface = 16001 },'
    .. ' modules = { { name = "AuroBags", status = "ready", enabled = true, active = false } } },'), "--saved")
assert(not exited, text)
assert(text:find("AuroUI 0.2.0-dev", 1, true) and text:find("ON IN SETTINGS, NOT RUNNING", 1, true))
assert(text:find("#1 my bags are empty\n  While: in combat", 1, true), text)
assert(select(2, text:gsub("my bags are empty", "")) == 1, "the note is listed once")
assert(text:find("AuroEngine / session.start", 1, true) and text:find("engine, AuroBags", 1, true))
-- Failing now, then failed before, then fine.
local now, before, fine = text:find("AuroBags:running", 1, true), text:find("AuroChat:line.shown", 1, true),
    text:find("AuroEngine:log.kept", 1, true)
assert(now < before and before < fine and text:find("(passed the last time)  <- lines missing", 1, true))
-- A log from before snapshots, and a file without one.
text, exited = decode(savedFile(""), "--saved")
assert(not exited and text:find("my bags are empty", 1, true), text)
text, exited = decode("SomethingElse = 1", "--saved")
assert(exited == 1 and text:find("No AuroUI log", 1, true), text)
os.remove(path)
print("AuroUI: report code decoder passed")

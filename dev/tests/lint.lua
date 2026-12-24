-- Static checks over every AuroUI Lua file listed in a TOC (embedded libraries
-- excluded):
--   * the file compiles;
--   * it writes no globals except the saved variables and slash names it owns;
--   * module code reads restricted values through AuroEngine.IsSecret, never
--     issecretvalue or AuroClient directly, so one helper decides for all;
--   * only UI.CopyText (AuroEngine/Widgets.lua) makes a multi-line edit box: the
--     client leaves one with a lot of text blank, so it splits long text;
--   * a TODO, FIXME or XXX names a tracked issue (#123), so notes do not pile up.
-- Every tracked text file is also checked for names of other UI suites'
-- addons: AuroUI stands on its own and its files name no predecessor.
-- Pure Lua: no luac needed. The compile check uses loadfile, and global writes
-- come from a small parser that tracks local scopes (checked against a sample
-- below before the real files are linted).
local ADDONS = { "AuroEngine", "AuroFrames", "AuroBars", "AuroTips", "AuroClick", "AuroMaps", "AuroPanel", "AuroChat",
    "AuroBags", "AuroPlates", "AuroMeter", "AuroAlts", "AuroFishing", "AuroGuild", "AuroNavigation" }

-- Client templates that are behaviour, not look, like the Secure* ones:
-- the aura container (the only aura display Forever allows in combat) and
-- the layer that keeps addon text out of the client's layout scripts, and
-- the bag item button (AuroBags fades its art and draws its own).
local behaviourTemplates = { CustomAuraContainerTemplate = true, DisableUntrustedLayoutScriptsTemplate = true,
    CooldownFrameTemplate = true, ContainerFrameItemButtonTemplate = true }

-- Globals each addon may assign. Everything else stays local or on its
-- namespace table.
local allowedGlobals = {
    AuroEngine = { AuroEngineDB = true, AuroEngineLog = true, SLASH_AUROENGINE1 = true },
    AuroFrames = {},
    AuroBars = {},
    AuroTips = {},
    AuroClick = {},
    -- The standard global minimap button libraries read, only while square.
    AuroMaps = { GetMinimapShape = true },
    AuroPanel = {},
    AuroChat = {},
    AuroBags = {},
    AuroPlates = {},
    AuroMeter = {},
    AuroAlts = {},
    AuroFishing = {},
    AuroGuild = {},
    -- The TomTom interface other addons call, TomTom's name for the arrow,
    -- and the key binding (Bindings.xml) with its names.
    AuroNavigation = { TomTom = true, TomTomCrazyArrow = true, AuroNavigation_FollowTarget = true,
        BINDING_HEADER_AURONAVIGATION = true, BINDING_NAME_AURONAVIGATION_FOLLOW_TARGET = true },
}

local function tocFiles(addon)
    local files = {}
    for line in io.lines(addon .. "/" .. addon .. ".toc") do
        local entry = line:match("^%s*([^#%s][^\r\n]-)%s*$")
        if entry and entry:match("%.lua$") and not entry:find("^Libs[\\/]") then
            files[#files + 1] = addon .. "/" .. entry:gsub("\\", "/")
        end
    end
    assert(#files > 0, addon .. " lists no Lua files")
    return files
end

local KEYWORDS = {}
for word in ("and break do else elseif end false for function goto if in local nil not or repeat return then true until while")
    :gmatch("%a+") do
    KEYWORDS[word] = true
end
local SYMBOLS2 = { [".."] = true, ["=="] = true, ["~="] = true, ["<="] = true, [">="] = true, ["<<"] = true,
    [">>"] = true, ["//"] = true, ["::"] = true }

-- Splits source that already compiles into tokens. A keyword or symbol is its
-- own kind; the rest are "name", "string", "number" and a final "eof".
local function tokenize(source)
    local tokens, pos, line, length = {}, 1, 1, #source
    local function push(kind, value, at)
        tokens[#tokens + 1] = { kind = kind, value = value, line = at or line }
    end
    -- Skips a long bracket ([[...]], [==[...]==]) at pos, if there is one.
    local function longBracket()
        local level = source:match("^%[(=*)%[", pos)
        if not level then
            return false
        end
        local close = "]" .. level .. "]"
        local finish = assert(source:find(close, pos, true), "unfinished long bracket")
        local _, newlines = source:sub(pos, finish):gsub("\n", "")
        line = line + newlines
        pos = finish + #close
        return true
    end
    while pos <= length do
        local c = source:sub(pos, pos)
        if c == "\n" then
            line = line + 1
            pos = pos + 1
        elseif c:find("^%s") then
            pos = pos + 1
        elseif source:sub(pos, pos + 1) == "--" then
            pos = pos + 2
            if not longBracket() then
                pos = source:find("\n", pos, true) or length + 1
            end
        elseif c == "[" and source:find("^%[=*%[", pos) then
            local start = line
            longBracket()
            push("string", nil, start)
        elseif c:find("^[%a_]") then
            local word = source:match("^[%w_]+", pos)
            pos = pos + #word
            push(KEYWORDS[word] and word or "name", word)
        elseif c:find("^%d") or source:find("^%.%d", pos) then
            local number = source:match("^0[xX][%x%.]*", pos)
            local exponent = "^[pP][%+%-]?%d+"
            if not number then
                number = source:match("^%d*%.?%d*", pos)
                exponent = "^[eE][%+%-]?%d+"
            end
            pos = pos + #number
            pos = pos + #(source:match(exponent, pos) or "")
            push("number")
        elseif c == '"' or c == "'" then
            local start = line
            pos = pos + 1
            while true do
                local at = assert(source:find("[\\\n" .. c .. "]", pos), "unfinished string")
                local found = source:sub(at, at)
                if found == c then
                    pos = at + 1
                    break
                elseif found == "\n" then
                    line = line + 1
                    pos = at + 1
                else
                    if source:sub(at + 1, at + 1) == "\n" then
                        line = line + 1
                    end
                    pos = at + 2
                end
            end
            push("string", nil, start)
        elseif source:sub(pos, pos + 2) == "..." then
            pos = pos + 3
            push("...")
        elseif SYMBOLS2[source:sub(pos, pos + 1)] then
            push(source:sub(pos, pos + 1))
            pos = pos + 2
        else
            push(c)
            pos = pos + 1
        end
    end
    push("eof")
    return tokens
end

local UNARY = { ["not"] = true, ["-"] = true, ["#"] = true, ["~"] = true }
local BINARY = {}
for op in ("+ - * / // % ^ .. == ~= < <= > >= and or & | ~ << >>"):gmatch("%S+") do
    BINARY[op] = true
end
local BLOCK_END = { eof = true, ["end"] = true, ["else"] = true, ["elseif"] = true, ["until"] = true }

-- Returns { name, line } for every assignment to a name no enclosing local
-- declares: plain assignments and "function Name()" statements.
local function globalWrites(source)
    local tokens = tokenize(source)
    local index, tok = 1, tokens[1]
    local scopes, writes = {}, {}
    local expression, explist, block, funcbody

    local function advance()
        index = index + 1
        tok = tokens[index]
    end
    local function check(kind)
        if tok.kind == kind then
            advance()
            return true
        end
        return false
    end
    local function expect(kind)
        if tok.kind ~= kind then
            error(("line %d: expected '%s' near '%s'"):format(tok.line, kind, tok.value or tok.kind), 0)
        end
        advance()
    end
    local function name()
        local token = tok
        expect("name")
        return token
    end
    local function open()
        scopes[#scopes + 1] = {}
    end
    local function close()
        scopes[#scopes] = nil
    end
    local function declare(word)
        scopes[#scopes][word] = true
    end
    local function assign(token)
        for i = #scopes, 1, -1 do
            if scopes[i][token.value] then
                return
            end
        end
        writes[#writes + 1] = { name = token.value, line = token.line }
    end

    local function tableConstructor()
        expect("{")
        while tok.kind ~= "}" do
            if check("[") then
                expression()
                expect("]")
                expect("=")
                expression()
            elseif tok.kind == "name" and tokens[index + 1].kind == "=" then
                advance()
                advance()
                expression()
            else
                expression()
            end
            if not (check(",") or check(";")) then
                break
            end
        end
        expect("}")
    end

    local function args()
        if check("string") then
            return
        elseif tok.kind == "{" then
            tableConstructor()
        else
            expect("(")
            if tok.kind ~= ")" then
                explist()
            end
            expect(")")
        end
    end

    -- Returns the name token when the expression is a bare name (a possible
    -- assignment target), nil for anything with a suffix or in parentheses.
    local function suffixed()
        local target
        if tok.kind == "name" then
            target = tok
            advance()
        else
            expect("(")
            expression()
            expect(")")
        end
        while true do
            if check(".") then
                name()
            elseif check("[") then
                expression()
                expect("]")
            elseif check(":") then
                name()
                args()
            elseif tok.kind == "(" or tok.kind == "{" or tok.kind == "string" then
                args()
            else
                break
            end
            target = nil
        end
        return target
    end

    local function simple()
        local kind = tok.kind
        if kind == "number" or kind == "string" or kind == "nil" or kind == "true" or kind == "false"
            or kind == "..." then
            advance()
        elseif kind == "{" then
            tableConstructor()
        elseif check("function") then
            funcbody(false)
        else
            suffixed()
        end
    end

    function expression()
        while UNARY[tok.kind] do
            advance()
        end
        simple()
        while BINARY[tok.kind] do
            advance()
            while UNARY[tok.kind] do
                advance()
            end
            simple()
        end
    end

    function explist()
        expression()
        while check(",") do
            expression()
        end
    end

    function funcbody(method)
        open()
        if method then
            declare("self")
        end
        expect("(")
        if tok.kind ~= ")" then
            repeat
                if not check("...") then
                    declare(name().value)
                end
            until not check(",")
        end
        expect(")")
        block()
        expect("end")
        close()
    end

    local function scopedBlock()
        open()
        block()
        close()
    end

    local function statement()
        local kind = tok.kind
        if check(";") or check("break") then
            return
        elseif check("::") then
            name()
            expect("::")
        elseif check("goto") then
            name()
        elseif check("do") then
            scopedBlock()
            expect("end")
        elseif check("while") then
            expression()
            expect("do")
            scopedBlock()
            expect("end")
        elseif check("repeat") then
            -- The until condition still sees the loop body's locals.
            open()
            block()
            expect("until")
            expression()
            close()
        elseif check("if") then
            expression()
            expect("then")
            scopedBlock()
            while check("elseif") do
                expression()
                expect("then")
                scopedBlock()
            end
            if check("else") then
                scopedBlock()
            end
            expect("end")
        elseif check("for") then
            local names = { name().value }
            if check("=") then
                explist()
            else
                while check(",") do
                    names[#names + 1] = name().value
                end
                expect("in")
                explist()
            end
            expect("do")
            open()
            for _, word in ipairs(names) do
                declare(word)
            end
            block()
            close()
            expect("end")
        elseif check("function") then
            local first, plain, method = name(), true, false
            while check(".") do
                name()
                plain = false
            end
            if check(":") then
                name()
                plain, method = false, true
            end
            if plain then
                assign(first)
            end
            funcbody(method)
        elseif check("local") then
            if check("function") then
                declare(name().value)
                funcbody(false)
            else
                local names = {}
                repeat
                    names[#names + 1] = name().value
                    if check("<") then
                        name()
                        expect(">")
                    end
                until not check(",")
                if check("=") then
                    explist()
                end
                for _, word in ipairs(names) do
                    declare(word)
                end
            end
        elseif check("return") then
            if not BLOCK_END[tok.kind] and tok.kind ~= ";" then
                explist()
            end
            check(";")
        else
            local targets = { suffixed() or false }
            if tok.kind == "=" or tok.kind == "," then
                while check(",") do
                    targets[#targets + 1] = suffixed() or false
                end
                expect("=")
                explist()
                for _, target in ipairs(targets) do
                    if target then
                        assign(target)
                    end
                end
            end
        end
        return kind
    end

    function block()
        while not BLOCK_END[tok.kind] do
            if statement() == "return" then
                break
            end
        end
    end

    open()
    block()
    expect("eof")
    return writes
end

-- The parser must find exactly these writes in a sample that covers each
-- way of declaring a local, before the real files are trusted to it.
do
    local sample = table.concat({
        "local a = 1 local b <const> = 2",
        "a, Shadow = 3, 4",
        "function Named() end",
        "local function helper(x) x = 1; Inner = x end",
        "function a.field() end function a:method() self = 1 end",
        "for i = 1, 2 do i = 3 end for k, v in pairs({}) do k, v = v, k end",
        "repeat local r = 1 until r",
        "do local d = 1 end d = 1",
        "local t = { key = 1, [\"s\"] = 2; 'x' } t.key, t[1] = 2, 3",
        "local s = [[",
        "Long = 1 ]] -- Comment = 2",
        "--[==[ Block = 3",
        "]==] t:call(function(...) local e = 'it\\'s' end) (t).k = 1",
        "local text = \"a\\",
        "b\" Last = 1 // 2",
    }, "\r\n")
    local expected = { "Shadow:2", "Named:3", "Inner:4", "d:8", "Last:15" }
    local found = {}
    for _, write in ipairs(globalWrites(sample)) do
        found[#found + 1] = write.name .. ":" .. write.line
    end
    assert(table.concat(found, " ") == table.concat(expected, " "),
        "lint's global write check found " .. table.concat(found, " ") .. " in its sample, expected "
            .. table.concat(expected, " "))
end

local problems = {}
local checked = 0
for _, addon in ipairs(ADDONS) do
    for _, path in ipairs(tocFiles(addon)) do
        checked = checked + 1
        local file = assert(io.open(path, "rb"))
        local source = file:read("*a")
        file:close()
        local chunk, compileError = (loadstring or load)(source, "@" .. path)
        if not chunk then
            problems[#problems + 1] = path .. " does not compile: " .. compileError
        else
            local ok, writes = pcall(globalWrites, source)
            if not ok then
                problems[#problems + 1] = path .. " could not be checked for global writes: " .. tostring(writes)
            else
                for _, write in ipairs(writes) do
                    if not allowedGlobals[addon][write.name] then
                        problems[#problems + 1] = path .. ":" .. write.line .. " writes the global " .. write.name
                    end
                end
            end
        end
        local number = 0
        for text in (source .. "\n"):gmatch("([^\n]*)\n") do
            number = number + 1
            local code = text:gsub("%-%-.*$", "")
            -- Opening Blizzard's windows from addon code taints them until the
            -- next reload, and the bars break in the next fight.
            local plain = code:gsub('"[^"]*"', '""')
            local opener = plain:match("%f[%w_.:]Toggle%u[%w_]*") or plain:match("%f[%w_]ShowUIPanel%f[^%w_]")
                or plain:match("%f[%w_]OpenAllBags%f[^%w_]") or plain:match("[%.:]Click%s*%(")
            if opener and opener ~= "ToggleDropDownMenu" and not path:find("/Libs/", 1, true) then
                problems[#problems + 1] = path .. ":" .. number .. " opens a Blizzard window with " .. opener
                    .. "; use AuroEngine.Opener"
            end
            -- Notes in comments or code need an issue number.
            for marker in text:gmatch("%f[%w](%u%u%u+)%f[^%w]") do
                if (marker == "TODO" or marker == "FIXME" or marker == "XXX") and not text:find("#%d+") then
                    problems[#problems + 1] = path .. ":" .. number .. " has a " .. marker
                        .. " without a tracked issue (#123)"
                end
            end
            if code:find("SetMultiLine(true)", 1, true) and not path:find("AuroEngine[\\/]Widgets%.lua$") then
                problems[#problems + 1] = path .. ":" .. number
                    .. " makes a multi-line edit box; use AuroEngine.UI.CopyText, which splits long text"
            end
            if addon ~= "AuroEngine"
                and (code:find("issecretvalue", 1, true) or code:find("AuroClient", 1, true)) then
                problems[#problems + 1] = path .. ":" .. number
                    .. " reads restricted values directly; use AuroEngine.IsSecret"
            end
            -- The engine draws its own flat controls: no Blizzard UI templates
            -- or GameFont objects (secure templates are behaviour, not look).
            if addon == "AuroEngine" then
                for name in code:gmatch("[%w_]*Template") do
                    if not name:find("^Secure") and not behaviourTemplates[name] then
                        problems[#problems + 1] = path .. ":" .. number .. " uses the Blizzard template " .. name
                    end
                end
                -- BlizzardFonts.lua restyles Blizzard's shared fonts (ENG-92); it
                -- never draws with them.
                if code:find("GameFont", 1, true) and not path:find("BlizzardFonts%.lua$") then
                    problems[#problems + 1] = path .. ":" .. number .. " uses a GameFont object; use engine.Media"
                end
            end
        end
    end
end

-- No tracked file names the suite AuroUI replaced or its addons (the
-- pattern is assembled so this file passes its own check).
local predecessor = "ev" .. "er"
local suiteNames = { "suit", "core", "bars", "frames", "chat", "maps", "click", "meter", "plates", "bags", "alts",
    "tips", "panel", "guild", "fishing", "comm" }
local tracked = assert(io.popen("git ls-files"), "git is needed to list the tracked files")
for path in tracked:lines() do
    if not path:find("/Libs/", 1, true) and not path:match("%.[tT][gG][aA]$") and not path:match("%.ttf$")
        and not path:match("%.png$") and not path:match("%.blp$") then
        local handle = io.open(path, "rb")
        local text = handle and handle:read("*a") or ""
        if handle then handle:close() end
        local number = 0
        for line in (text .. "\n"):gmatch("([^\n]*)\n") do
            number = number + 1
            local lower = line:lower()
            for _, name in ipairs(suiteNames) do
                if lower:find("%f[%w]" .. predecessor .. name) or lower:find("%f[%w]lib" .. predecessor .. name) then
                    problems[#problems + 1] = path .. ":" .. number .. " names another suite's addon"
                    break
                end
            end
            if lower:find("%f[%w]" .. predecessor .. " layout") or line:find("\"" .. predecessor .. "\"", 1, true) then
                problems[#problems + 1] = path .. ":" .. number .. " names another suite's layout"
            end
        end
    end
end
tracked:close()

if #problems > 0 then
    error("lint found problems:\n  " .. table.concat(problems, "\n  "), 0)
end
print("AuroUI: lint passed for " .. checked .. " files (compile, globals, restricted values, engine look, notes, names)")
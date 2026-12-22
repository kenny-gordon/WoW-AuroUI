-- Checks AuroUI's code against the real Forever client: every game event it
-- names, every C_ function it calls and every method it calls on a frame must
-- exist there. The test mock accepts any method name, so without this a
-- misspelled or retail-only name passes the tests and fails (or silently does
-- nothing) in game.
--
-- The names come from Blizzard's own interface code and are kept in
-- dev/client-api.txt, so the check (dev/tests/client-api.lua) needs no
-- download. After a client patch, or when the check does not know a name that
-- Blizzard's Lua defines, refresh the list from the repository root:
--   git clone --depth 1 -b forever https://github.com/Gethe/wow-ui-source ../wow-ui-source
--   <lua> dev/tools/client-api.lua update ../wow-ui-source
-- Without "update" it checks and prints what it does not know.
local LIST = "dev/client-api.txt"

-- Names the client has that Blizzard's documentation leaves out, or that
-- belong to another addon AuroUI talks to. Each needs a reason.
local KNOWN = dofile("dev/tools/client-api-known.lua")

local function read(path)
    local file = io.open(path, "rb")
    if not file then return nil end
    local text = file:read("*a")
    file:close()
    return text
end

local function lines(command)
    local list, pipe = {}, assert(io.popen(command))
    for line in pipe:lines() do list[#list + 1] = (line:gsub("\r$", "")) end
    pipe:close()
    return list
end

local function sorted(set)
    local list = {}
    for key in pairs(set) do list[#list + 1] = key end
    table.sort(list)
    return list
end

-- Comments go; text and code stay. A "--" inside a string is kept.
local function code(source)
    source = source:gsub("%-%-%[(=*)%[.-%]%1%]", function(_) return "" end)
    return (source:gsub("[^\r\n]+", function(line)
        local quote, i = nil, 1
        while i <= #line do
            local c = line:sub(i, i)
            if quote then
                if c == "\\" then i = i + 1 elseif c == quote then quote = nil end
            elseif c == '"' or c == "'" then quote = c
            elseif c == "-" and line:sub(i + 1, i + 1) == "-" then return line:sub(1, i - 1) end
            i = i + 1
        end
        return line
    end))
end

-- How the client's events start. Text that only looks like one goes in
-- dev/tools/client-api-known.lua.
local STARTS = {}
for start in ("ACTIONBAR ACTIVE_TALENT ADDON BAG BANKFRAME CHAT_MSG CINEMATIC COMBAT CURRENCY CURSOR GLOBAL_MOUSE"
    .. " GROUP GUILD GUILDBANK GUILDBANKBAGSLOTS GUILDBANKFRAME GUILDBANKLOG INSPECT ITEM_DATA ITEM_LOCK LOOT MAIL"
    .. " MERCHANT MINIMAP MIRROR MODIFIER_STATE NAME_PLATE PET PLAYER PLAYERBANKSLOTS PLAYERREAGENTBANKSLOTS QUEST"
    .. " RAID_TARGET READY_CHECK RUNE SKILL SPELL SPELLS SUPER_TRACKING TRADE TRADE_SKILL UNIT UPDATE USER_WAYPOINT"
    .. " WAYPOINT ZONE"):gmatch("%S+") do
    STARTS[#STARTS + 1] = start .. "_"
end
local function isEventName(name)
    for _, start in ipairs(STARTS) do
        if name:sub(1, #start) == start and #name > #start then return true end
    end
    return false
end

-- What AuroUI uses --------------------------------------------------------------------

-- sources: path -> text, AuroUI's tracked files by default (dev/tests/client-api.lua
-- passes a sample).
local function usage(sources)
    local used = { event = {}, api = {}, method = {} }
    local defined = {}
    if not sources then
        sources = {}
        for _, path in ipairs(lines("git ls-files \"Auro*/*.lua\"")) do sources[path] = read(path) end
    end
    for _, path in ipairs(sorted(sources)) do
        local source = code(sources[path])
        for name in source:gmatch("function%s+[%w_%.]+:([%a_][%w_]*)") do defined[name] = true end
        for name in source:gmatch("function%s+[%w_]+[%w_%.]*%.([%a_][%w_]*)") do defined[name] = true end
        for name in source:gmatch("[%.%s{,]([%a_][%w_]*)%s*=%s*[%w_%(]") do defined[name] = true end
        if not path:find("/Libs/", 1, true) then
            local number = 0
            for line in (source .. "\n"):gmatch("([^\n]*)\n") do
                number = number + 1
                local at = path .. ":" .. number
                local function note(kind, name) used[kind][name] = used[kind][name] or at end
                -- Event names: text, or a table's key, in capitals that starts like one.
                for name in line:gmatch("[\"'](%u[%u%d]*_[%u%d_]*)[\"']") do
                    if isEventName(name) then note("event", name) end
                end
                local key = line:match("^%s*(%u[%u%d]*_[%u%d_]*)%s*=")
                if key and isEventName(key) then note("event", key) end
                for api in line:gmatch("%f[%w_.](C_%u[%w_]*%.%a[%w_]*)") do note("api", api) end
                for name in line:gmatch("[%w_%]%)]:(%u[%w_]*)%s*[%({\"']") do note("method", name) end
            end
        end
    end
    for name in pairs(defined) do used.method[name] = nil end
    return used
end

-- The list ----------------------------------------------------------------------------

local function readList()
    local list = { event = {}, api = {}, method = {}, lua = {} }
    for line in (read(LIST) or ""):gmatch("[^\r\n]+") do
        local kind, names = line:match("^(%a+)%s+(.+)$")
        if kind and list[kind] then
            -- "api C_Item: GetItemInfo ..." shares one prefix.
            local prefix, rest = names:match("^([%w_]+):%s*(.+)$")
            for name in (rest or names):gmatch("%S+") do
                list[kind][prefix and (prefix .. "." .. name) or name] = true
            end
        end
    end
    list.client = (read(LIST) or ""):match("# Client: ([^\r\n]+)")
    return list
end

local function check(sources)
    local list, used, problems = readList(), usage(sources), {}
    assert(next(list.event) and next(list.api) and next(list.method), LIST .. " is missing or empty")
    local count = 0
    for kind, names in pairs(used) do
        for _, name in ipairs(sorted(names)) do
            count = count + 1
            local known = list[kind][name] or (kind ~= "event" and list.lua[name]) or KNOWN[name]
            if not known then
                problems[#problems + 1] = names[name] .. " uses the " .. (kind == "api" and "client function" or kind)
                    .. " " .. name .. ", which Forever does not have"
            end
        end
    end
    table.sort(problems)
    return problems, count, list.client
end

-- Reading Blizzard's code --------------------------------------------------------------

local function update(source)
    local docs = lines("ls \"" .. source .. "/Interface/AddOns/Blizzard_APIDocumentationGenerated\"")
    local list = { event = {}, api = {}, method = {}, lua = {} }
    -- Any constant they name: a value that can be indexed and counted with.
    local stub = {}
    local function same() return stub end
    setmetatable(stub, { __index = same, __add = same, __sub = same, __mul = same, __div = same, __unm = same })
    -- The documentation files are data tables handed to AddDocumentationTable;
    -- they run with nothing else in reach.
    local env = { Enum = stub, Constants = stub, APIDocumentation = {} }
    function env.APIDocumentation:AddDocumentationTable(doc)
        for _, item in ipairs(doc.Events or {}) do
            if item.LiteralName then list.event[item.LiteralName] = true end
        end
        for _, item in ipairs(doc.Functions or {}) do
            if doc.Type == "ScriptObject" then list.method[item.Name] = true
            elseif doc.Namespace then list.api[doc.Namespace .. "." .. item.Name] = true end
        end
    end
    local count = 0
    for _, name in ipairs(docs) do
        if name:match("%.lua$") then
            local text = assert(read(source .. "/Interface/AddOns/Blizzard_APIDocumentationGenerated/" .. name))
            local chunk
            if setfenv then
                chunk = assert(loadstring(text, "@" .. name))
                setfenv(chunk, env)
            else
                chunk = assert(load(text, "@" .. name, "t", env))
            end
            chunk()
            count = count + 1
        end
    end
    assert(count > 100, "no API documentation found in " .. source)
    -- Used names that only Blizzard's Lua defines (mixins, C_ helpers).
    local used, wanted = usage(), {}
    for kind, names in pairs(used) do
        for name in pairs(names) do
            if kind ~= "event" and not list[kind][name] then wanted[name] = true end
        end
    end
    for _, path in ipairs(lines("find \"" .. source .. "/Interface/AddOns\" -name '*.lua'"
        .. " -not -path '*APIDocumentation*'")) do
        for line in (read(path) or ""):gmatch("[^\r\n]+") do
            for name in line:gmatch("function%s+[%w_%.]+[:%.]([%a_][%w_]*)") do
                if wanted[name] then list.lua[name] = true end
            end
            local api = line:match("function%s+(C_%u[%w_]*%.[%w_]+)") or line:match("^%s*(C_%u[%w_]*%.[%w_]+)%s*=")
            if api and wanted[api] then list.lua[api] = true end
            local name = line:match("%.([%a_][%w_]*)%s*=")
            if name and wanted[name] then list.lua[name] = true end
        end
    end
    local out = {
        "# What the Forever client offers addons, from Blizzard's own interface code.",
        "# Written by dev/tools/client-api.lua; do not edit. \"lua\" names are the ones",
        "# AuroUI uses that Blizzard defines in Lua instead of its documentation.",
        "# Client: " .. ((read(source .. "/version.txt") or "unknown"):match("%S+") or "unknown"),
    }
    local function row(prefix, names)
        local line = prefix
        for _, name in ipairs(names) do
            if #line + #name > 118 then
                out[#out + 1] = line
                line = prefix
            end
            line = line .. " " .. name
        end
        if line ~= prefix then out[#out + 1] = line end
    end
    row("event", sorted(list.event))
    row("method", sorted(list.method))
    local spaces = {}
    for name in pairs(list.api) do
        local space, fn = name:match("^(.-)%.(.+)$")
        spaces[space] = spaces[space] or {}
        spaces[space][fn] = true
    end
    for _, space in ipairs(sorted(spaces)) do row("api " .. space .. ":", sorted(spaces[space])) end
    row("lua", sorted(list.lua))
    local crlf = (read(LIST) or ""):find("\r\n", 1, true)
    local file = assert(io.open(LIST, "wb"))
    file:write((table.concat(out, crlf and "\r\n" or "\n")) .. (crlf and "\r\n" or "\n"))
    file:close()
    print("Wrote " .. LIST)
end

local mode, source = ...
if mode == nil and arg then mode, source = arg[1], arg[2] end
if mode == "update" then
    update(assert(source, "name the folder of Blizzard's interface code"))
end
if mode ~= "module" then
    local problems, count, client = check()
    for _, line in ipairs(problems) do print(line) end
    print(#problems .. " unknown of " .. count .. " names (client " .. tostring(client) .. ").")
    if #problems > 0 then os.exit(1) end
end
return { check = check }

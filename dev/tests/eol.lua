-- Line endings of every text file git tracks, as checked out:
--   * no file mixes endings or has a lone CR (a line the editor joined);
--   * every file uses the checkout's ending (CRLF on Windows with
--     core.autocrlf, LF elsewhere), except the files meant to stay LF.
-- Git stores LF, so this checks the working copies editors write to.
local list = assert(io.popen("git ls-files --eol"), "git is needed to list the tracked files")
local files, MEANT_LF = {}, {}
for line in list:lines() do
    local attributes, path = line:match("^%S+%s+%S+%s+attr/(.-)%s*\t(.+)$")
    if path then
        files[#files + 1] = path
        -- .gitattributes eol=lf: shell scripts for bash and docs kept as written.
        if attributes:find("eol=lf", 1, true) then MEANT_LF[path] = true end
    end
end
list:close()
assert(#files > 0, "git listed no files; run this from the repository")
assert(next(MEANT_LF), ".gitattributes lists no LF files")

local function endings(text)
    local crlf, lf, cr = 0, 0, 0
    local pos = 1
    while true do
        local at = text:find("[\r\n]", pos)
        if not at then break end
        if text:sub(at, at + 1) == "\r\n" then
            crlf = crlf + 1
            pos = at + 2
        elseif text:sub(at, at) == "\n" then
            lf = lf + 1
            pos = at + 1
        else
            cr = cr + 1
            pos = at + 1
        end
    end
    return crlf, lf, cr
end

local kinds, problems = {}, {}
local counts = { crlf = 0, lf = 0 }
for _, path in ipairs(files) do
    local handle = io.open(path, "rb")
    if handle then
        local text = handle:read("*a")
        handle:close()
        if not text:find("\0", 1, true) then
            local crlf, lf, cr = endings(text)
            if cr > 0 then
                problems[#problems + 1] = path .. ": " .. cr .. " lone CR(s)"
            elseif crlf > 0 and lf > 0 then
                problems[#problems + 1] = path .. ": mixed, " .. crlf .. " CRLF and " .. lf .. " LF"
            elseif crlf > 0 or lf > 0 then
                kinds[path] = crlf > 0 and "crlf" or "lf"
                if not MEANT_LF[path] then counts[kinds[path]] = counts[kinds[path]] + 1 end
            end
        end
    end
end

local expected = counts.crlf >= counts.lf and "crlf" or "lf"
for _, path in ipairs(files) do
    local kind = kinds[path]
    if kind and MEANT_LF[path] and kind ~= "lf" then
        problems[#problems + 1] = path .. ": should stay LF"
    elseif kind and not MEANT_LF[path] and kind ~= expected then
        problems[#problems + 1] = path .. ": " .. kind:upper() .. " in a " .. expected:upper() .. " checkout"
    end
end

assert(#problems == 0, "line endings:\n  " .. table.concat(problems, "\n  "))
print("Line endings: " .. (counts.crlf + counts.lf) .. " text files, all " .. expected:upper() .. " but "
    .. "the LF ones, none mixed")

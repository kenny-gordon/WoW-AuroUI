-- Guards the libraries AuroEngine bundles in AuroEngine/Libs. Run from the
-- repository root with Lua 5.1 or 5.4 and git on PATH:
--
--   lua dev/tools/libs.lua check     every library folder matches its tree in
--                                    dev/libs.pin (the tests and release
--                                    packaging run this, offline)
--   lua dev/tools/libs.lua pin       after an intended library change is
--                                    committed: write the new trees to the pin
--   lua dev/tools/libs.lua libauro   fetch WoW-LibAuro at the commit in the
--                                    pin, check that the embedded copy is that
--                                    commit's code, and run LibAuro's own
--                                    tests (needs network; CI runs it)
--   lua dev/tools/libs.lua libauro <path>
--                                    the same, with your own WoW-LibAuro
--                                    clone instead of fetching one
--   lua dev/tools/libs.lua update <path> [commit]
--                                    copy LibAuro's code from your clone at
--                                    the commit (default: its HEAD, which
--                                    must be on its main branch) into
--                                    AuroEngine/Libs/LibAuro and record the
--                                    commit; then commit and run "pin"
--
-- WoW-LibAuro is the home of LibAuro. AuroUI embeds a copy of one of its
-- commits: LICENSE.txt, LibStub and the Auro*-1.0 folders, unchanged.

local PIN = "dev/libs.pin"
local LIBS = "AuroEngine/Libs"
local LIBAURO = LIBS .. "/LibAuro"
local FETCHED = ".libauro" -- where "libauro" fetches WoW-LibAuro (git-ignored)

-- Runs a shell command; returns its output and whether it succeeded. (Lua
-- 5.1 cannot report an exit status, so success is an echoed marker.)
local function run(command)
    local handle = assert(io.popen(command .. " 2>&1 && echo AUROUI-OK"), "could not run " .. command)
    local output = handle:read("*a")
    handle:close()
    local before = output:match("^(.-)AUROUI%-OK%s*$")
    return before or output, before ~= nil
end

local function quote(text)
    return '"' .. text:gsub('"', '\\"') .. '"'
end

local function read(path)
    local file = io.open(path, "rb")
    if not file then return nil end
    local text = file:read("*a")
    file:close()
    return text
end

-- The pin: { libauro = { url = ..., commit = ... }, trees = { [folder] = tree }, order = { folder, ... } }
local function readPin()
    local text = read(PIN)
    if not text then return nil, PIN .. " is missing" end
    local pin = { trees = {}, order = {} }
    for line in text:gmatch("[^\r\n]+") do
        if not line:match("^%s*#") and line:match("%S") then
            local url, commit = line:match("^libauro%s+(%S+)%s+(%x+)%s*$")
            local folder, tree = line:match("^tree%s+(%S+)%s+(%x+)%s*$")
            if url then
                pin.libauro = { url = url, commit = commit }
            elseif folder then
                pin.trees[folder] = tree
                pin.order[#pin.order + 1] = folder
            else
                return nil, PIN .. " has a line it does not understand: " .. line
            end
        end
    end
    if not pin.libauro then return nil, PIN .. " has no libauro line" end
    return pin
end

local HEADER = [[
# The libraries AuroEngine bundles, each pinned to its git tree, so the tests
# and release packaging fail when one changes by accident. After an intended
# change, commit it and run `lua dev/tools/libs.lua pin`.
#
# libauro <repository> <commit>: the WoW-LibAuro commit embedded in
# AuroEngine/Libs/LibAuro. CI checks the embedded copy against it.
]]

local function writePin(pin)
    local lines = { HEADER, "libauro " .. pin.libauro.url .. " " .. pin.libauro.commit }
    for _, folder in ipairs(pin.order) do lines[#lines + 1] = "tree " .. folder .. " " .. pin.trees[folder] end
    local file = assert(io.open(PIN, "wb"))
    file:write(table.concat(lines, "\n") .. "\n")
    file:close()
end

-- The library folders in AuroEngine/Libs at HEAD, with their trees.
local function committedFolders()
    local output, ok = run("git ls-tree HEAD " .. LIBS .. "/")
    if not ok then return nil, "git could not list " .. LIBS .. " at HEAD" end
    local list = {}
    for kind, tree, path in output:gmatch("%d+ (%a+) (%x+)\t([^\r\n]+)") do
        if kind == "tree" then list[#list + 1] = { folder = path, tree = tree } end
    end
    table.sort(list, function(a, b) return a.folder < b.folder end)
    return list
end

-- Returns the list of problems (empty when all is well).
local function check()
    local pin, failure = readPin()
    if not pin then return { failure } end
    local folders
    folders, failure = committedFolders()
    if not folders then return { failure } end
    local problems, seen = {}, {}
    for _, entry in ipairs(folders) do
        seen[entry.folder] = true
        local pinned = pin.trees[entry.folder]
        if not pinned then
            problems[#problems + 1] = entry.folder .. " is not in " .. PIN
        elseif pinned ~= entry.tree then
            problems[#problems + 1] = entry.folder .. " (tree " .. entry.tree .. ") does not match " .. PIN
        end
    end
    for _, folder in ipairs(pin.order) do
        if not seen[folder] then problems[#problems + 1] = PIN .. " lists " .. folder .. ", which is not committed" end
    end
    local changed = run("git status --porcelain -- " .. LIBS)
    if changed:find("%S") then problems[#problems + 1] = LIBS .. " has uncommitted changes" end
    return problems
end

local function pinTrees()
    local pin, failure = readPin()
    if not pin then return nil, failure end
    local folders
    folders, failure = committedFolders()
    if not folders then return nil, failure end
    pin.trees, pin.order = {}, {}
    for _, entry in ipairs(folders) do
        pin.trees[entry.folder] = entry.tree
        pin.order[#pin.order + 1] = entry.folder
    end
    writePin(pin)
    return #folders
end

-- LibAuro's shipped files: LICENSE.txt, LibStub/ and the Auro*-1.0/ folders.
local function shipped(path)
    return path == "LICENSE.txt" or path:match("^LibStub/") or path:match("^Auro[%w]+%-%d+%.%d+/")
end

-- { [path] = blob } of git ls-tree -r output, keeping shipped files only.
local function blobs(output, keep)
    local list = {}
    for blob, path in output:gmatch("%d+ blob (%x+)\t([^\r\n]+)") do
        if not keep or keep(path) then list[path] = blob end
    end
    return list
end

-- Compares the committed embedded copy with the clone's commit.
local function compare(clone, commit)
    local problems = {}
    local theirs, ok = run("git -C " .. quote(clone) .. " ls-tree -r " .. commit)
    if not ok then return { "the WoW-LibAuro clone does not have commit " .. commit } end
    local ours
    ours, ok = run("git ls-tree -r HEAD:" .. LIBAURO)
    if not ok then return { "git could not read " .. LIBAURO .. " at HEAD" } end
    local want, have = blobs(theirs, shipped), blobs(ours)
    for path, blob in pairs(want) do
        if not have[path] then
            problems[#problems + 1] = LIBAURO .. "/" .. path .. " is missing"
        elseif have[path] ~= blob then
            problems[#problems + 1] = LIBAURO .. "/" .. path .. " differs from WoW-LibAuro " .. commit:sub(1, 7)
        end
    end
    for path in pairs(have) do
        if not want[path] then problems[#problems + 1] = LIBAURO .. "/" .. path .. " is not in WoW-LibAuro" end
    end
    table.sort(problems)
    return problems
end

-- The clone's main branch: origin/main when it has a remote, else main.
local function mainBranch(clone)
    local _, ok = run("git -C " .. quote(clone) .. " rev-parse --verify -q origin/main")
    return ok and "origin/main" or "main"
end

local function onMain(clone, commit)
    local _, ok = run("git -C " .. quote(clone) .. " merge-base --is-ancestor " .. commit .. " " .. mainBranch(clone))
    return ok
end

local function fetch(url)
    if read(FETCHED .. "/.git/HEAD") then
        local output, ok = run("git -C " .. FETCHED .. " fetch -q origin")
        if not ok then return nil, "git could not fetch " .. url .. ": " .. output end
    else
        local output, ok = run("git clone -q " .. quote(url) .. " " .. FETCHED)
        if not ok then return nil, "git could not clone " .. url .. ": " .. output end
    end
    return FETCHED
end

local function lua()
    local i, interpreter = -1, nil
    while arg and arg[i] do interpreter = arg[i]; i = i - 1 end
    return interpreter or "lua"
end

local function libauro(clone)
    local pin, failure = readPin()
    if not pin then return { failure } end
    local commit = pin.libauro.commit
    if not clone then
        clone, failure = fetch(pin.libauro.url)
        if not clone then return { failure } end
    end
    local problems = compare(clone, commit)
    if #problems > 0 then return problems end
    if not onMain(clone, commit) then
        return { "WoW-LibAuro " .. commit:sub(1, 7) .. " is not on its main branch" }
    end
    -- LibAuro's tests, from that commit, in a scratch worktree.
    local work = clone .. "/.auroui-tests"
    run("git -C " .. quote(clone) .. " worktree remove --force .auroui-tests")
    local output, ok = run("git -C " .. quote(clone) .. " worktree add -q --detach .auroui-tests " .. commit)
    if not ok then return { "git could not check out " .. commit .. ": " .. output } end
    output, ok = run("cd " .. quote(work) .. " && " .. quote(lua()) .. " tests/run_all.lua")
    run("git -C " .. quote(clone) .. " worktree remove --force .auroui-tests")
    io.write(output)
    if not ok then return { "LibAuro's tests failed at " .. commit:sub(1, 7) } end
    return {}
end

local function update(clone, commit)
    local pin, failure = readPin()
    if not pin then return nil, failure end
    local output, ok = run("git -C " .. quote(clone) .. " rev-parse --verify " .. (commit or "HEAD") .. "^{commit}")
    commit = output:match("^(%x+)")
    if not ok or not commit then return nil, "not a commit in " .. clone end
    if not onMain(clone, commit) then return nil, "WoW-LibAuro " .. commit:sub(1, 7) .. " is not on its main branch" end
    output, ok = run("git rm -r -q --ignore-unmatch " .. LIBAURO)
    if not ok then return nil, output end
    run("git clean -fdq -- " .. LIBAURO)
    local tree
    tree, ok = run("git -C " .. quote(clone) .. " ls-tree -r --name-only " .. commit)
    if not ok then return nil, tree end
    local paths = {}
    for path in tree:gmatch("[^\r\n]+") do if shipped(path) then paths[#paths + 1] = quote(path) end end
    output, ok = run("git -C " .. quote(clone) .. " archive --format=tar --prefix=" .. LIBAURO .. "/ " .. commit
        .. " -- " .. table.concat(paths, " ") .. " | tar -xf -")
    if not ok then return nil, "copying failed: " .. output end
    run("git add -- " .. LIBAURO)
    pin.libauro.commit = commit
    writePin(pin)
    return commit
end

local mode, a, b = ...
if mode == "module" then
    return { check = check, readPin = readPin }
end
local function finish(problems, success)
    if #problems > 0 then
        io.stderr:write("Library check failed:\n  " .. table.concat(problems, "\n  ") .. "\n")
        os.exit(1)
    end
    print(success)
end
if mode == "check" then
    finish(check(), "Every library in " .. LIBS .. " matches " .. PIN .. ".")
elseif mode == "pin" then
    local count, failure = pinTrees()
    if not count then finish({ failure }) end
    print("Pinned " .. count .. " library folders in " .. PIN .. ".")
elseif mode == "libauro" then
    finish(libauro(a), "The embedded LibAuro is WoW-LibAuro's pinned commit, and its tests pass.")
elseif mode == "update" and a then
    local commit, failure = update(a, b)
    if not commit then finish({ failure }) end
    print("Copied WoW-LibAuro " .. commit:sub(1, 7) .. " into " .. LIBAURO .. ". Commit it, then run: lua dev/tools/libs.lua pin")
else
    io.stderr:write("Usage: lua dev/tools/libs.lua check | pin | libauro [path] | update <path> [commit]\n")
    os.exit(2)
end

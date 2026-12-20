-- Release checks and packaging. Run from the repository root with any Lua 5.1+
-- and git on PATH:
--   lua dev/tools/release.lua check [vX.Y.Z]     the checks below; with a tag,
--                                                 the version must match it
--   lua dev/tools/release.lua archive vX.Y.Z [out.zip]
--                                                 the checks, then the archive
-- The checks:
--   * every addon's TOC carries the same ## Version;
--   * with a tag, that version is the tag without its "v" and is a release
--     version (engine.RELEASE_VERSION in AuroEngine/Version.lua, the same
--     pattern the engine reads at runtime);
--   * the embedded LibAuro matches the tree in dev/libauro.pin;
--   * no addon file is stored with CRLF or mixed line endings, so the archive
--     (built from what git stores) has one ending throughout;
--   * for an archive, the addon folders have no uncommitted changes.
-- The archive holds only the addon folders, at its root, as committed at HEAD.
-- dev/tests/release.lua runs the checks that need no tag on every test run.

local function run(command)
    local handle = assert(io.popen(command .. " 2>&1"), "could not run " .. command)
    local output = handle:read("a")
    local ok = handle:close()
    return output, ok
end

local function read(path)
    local file = io.open(path, "rb")
    if not file then return nil end
    local text = file:read("a")
    file:close()
    return text
end

-- The addon folders: top-level folders holding a TOC of their own name.
local function addons()
    local list, seen = {}, {}
    for path in run("git ls-files"):gmatch("[^\r\n]+") do
        local folder, toc = path:match("^([^/]+)/([^/]+)%.toc$")
        if folder and folder == toc and not seen[folder] then
            seen[folder] = true
            list[#list + 1] = folder
        end
    end
    table.sort(list)
    return list
end

local function tocVersion(addon)
    local text = read(addon .. "/" .. addon .. ".toc") or ""
    return text:match("\n## Version:%s*([^\r\n]-)%s*\r?\n") or text:match("^## Version:%s*([^\r\n]-)%s*\r?\n")
end

local function releasePattern()
    local source = assert(read("AuroEngine/Version.lua"), "AuroEngine/Version.lua is missing")
    return (assert(source:match('\nengine%.RELEASE_VERSION = "([^"]+)"'), "engine.RELEASE_VERSION not found"))
end

local function pinnedTree()
    local text = assert(read("dev/libauro.pin"), "dev/libauro.pin is missing")
    return (assert(text:match("\ntree (%x+)"), "dev/libauro.pin has no tree line"))
end

-- Returns the list of problems (empty when all is well) and the version.
local function check(tag, needClean)
    local problems, list = {}, addons()
    if #list == 0 then return { "no addon folders found; run from the repository root" } end
    local version
    for _, addon in ipairs(list) do
        local found = tocVersion(addon)
        if not found then
            problems[#problems + 1] = addon .. ".toc has no ## Version"
        elseif not version then
            version = found
        elseif found ~= version then
            problems[#problems + 1] = addon .. ".toc is " .. found .. ", AuroEngine and the rest are " .. version
        end
    end
    if tag then
        local wanted = tag:match("^v(.+)$")
        if not wanted then
            problems[#problems + 1] = "the tag " .. tag .. " does not start with v"
        elseif version ~= wanted then
            problems[#problems + 1] = "the TOCs say " .. tostring(version) .. " but the tag is " .. tag
        end
        if version and not version:match(releasePattern()) then
            problems[#problems + 1] = tostring(version) .. " is not a release version (engine.RELEASE_VERSION)"
        end
    end

    local tree, ok = run("git rev-parse HEAD:AuroEngine/Libs/LibAuro")
    tree = tree:match("%x+")
    if not ok or not tree then
        problems[#problems + 1] = "git could not read AuroEngine/Libs/LibAuro at HEAD"
    elseif tree ~= pinnedTree() then
        problems[#problems + 1] = "the embedded LibAuro (tree " .. tree .. ") does not match dev/libauro.pin"
    end
    local changed = run("git status --porcelain -- AuroEngine/Libs/LibAuro")
    if changed:find("%S") then
        problems[#problems + 1] = "the embedded LibAuro has uncommitted changes"
    end

    local eol = run("git ls-files --eol -- " .. table.concat(list, " "))
    for line in eol:gmatch("[^\r\n]+") do
        local index, path = line:match("^i/(%S+)%s.-\t(.+)$")
        if index == "crlf" or index == "mixed" then
            problems[#problems + 1] = path .. " is stored with " .. index .. " line endings"
        end
    end

    if needClean then
        local dirty = run("git status --porcelain -- " .. table.concat(list, " "))
        if dirty:find("%S") then problems[#problems + 1] = "the addon folders have uncommitted changes" end
    end
    return problems, version, list
end

local function archive(tag, out)
    local problems, version, list = check(tag, true)
    if #problems > 0 then return nil, problems end
    out = out or ("AuroUI-" .. version .. ".zip")
    local output, ok = run("git archive --format=zip -o " .. out .. " HEAD -- " .. table.concat(list, " "))
    if not ok then return nil, { "git archive failed: " .. output } end
    return out, list
end

local mode, tag, out = ...
if mode == "module" then
    return { check = check, addons = addons, tocVersion = tocVersion, releasePattern = releasePattern,
        pinnedTree = pinnedTree }
end
if mode == "check" then
    local problems, version, list = check(tag, false)
    if #problems > 0 then
        io.stderr:write("Release check failed:\n  " .. table.concat(problems, "\n  ") .. "\n")
        os.exit(1)
    end
    print("Release check passed: " .. #list .. " addons at " .. version .. (tag and (", tag " .. tag) or "") .. ".")
elseif mode == "archive" and tag then
    local file, detail = archive(tag, out)
    if not file then
        io.stderr:write("Release not packaged:\n  " .. table.concat(detail, "\n  ") .. "\n")
        os.exit(1)
    end
    print("Wrote " .. file .. " with " .. #detail .. " addon folders.")
else
    io.stderr:write("Usage: lua dev/tools/release.lua check [vX.Y.Z] | archive vX.Y.Z [out.zip]\n")
    os.exit(2)
end

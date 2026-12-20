-- The release checks that hold on every commit (dev/tools/release.lua): every
-- TOC carries the same version, every bundled library matches dev/libs.pin,
-- and no addon file is stored with CRLF. A development version is not a
-- release, a tag that does not match the TOCs is refused, and so is one
-- with no dated CHANGELOG.md section.
local release = assert(loadfile("dev/tools/release.lua"))("module")

local list = release.addons()
assert(#list == 15, "15 addon folders, found " .. #list)
local problems, version = release.check(nil, false)
assert(#problems == 0, "release check:\n  " .. table.concat(problems, "\n  "))

-- The pattern is the engine's own.
local pattern = release.releasePattern()
assert(("1.2.3"):match(pattern) and not ("0.1.0-dev"):match(pattern) and not ("unknown"):match(pattern))

-- A tag must match the TOCs, and only a release version can be tagged.
problems = release.check("v9.9.9", false)
assert(table.concat(problems, "\n"):find("but the tag is v9.9.9", 1, true))
if not version:match(pattern) then
    problems = release.check("v" .. version, false)
    assert(table.concat(problems, "\n"):find("is not a release version", 1, true))
end
problems = release.check(version, false)
assert(table.concat(problems, "\n"):find("does not start with v", 1, true))

-- Release notes come from CHANGELOG.md; a tagged version needs a dated section.
local body, note = release.changelogSection("0.1.0")
assert(body and body:find("First release", 1, true) and note:match("^%d+%-%d+%-%d+$"), "0.1.0 changelog section")
assert(release.changelogSection("9.9.9") == nil)
problems = release.check("v9.9.9", false)
assert(table.concat(problems, "\n"):find("CHANGELOG.md has no section for 9.9.9", 1, true))

print("AuroUI: release checks (versions, tag, library pins, line endings) passed")

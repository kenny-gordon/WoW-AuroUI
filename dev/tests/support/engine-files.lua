-- AuroEngine's own Lua files in TOC order (libraries excluded), without ".lua".
local files = {}
local toc = assert(io.open("AuroEngine/AuroEngine.toc", "r"))
for line in toc:lines() do
    local entry = line:match("^%s*([^#%s].-)%s*$")
    if entry and not entry:find("^Libs[\\/]") and entry:match("%.lua$") then
        files[#files + 1] = entry:gsub("%.lua$", "")
    end
end
toc:close()
return files

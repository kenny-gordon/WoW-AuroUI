-- Static checks over every AuroUI Lua file listed in a TOC (embedded libraries
-- excluded):
--   * the file compiles;
--   * it writes no globals except the saved variables and slash names it owns;
--   * module code reads restricted values through AuroEngine.IsSecret, never
--     issecretvalue or AuroClient directly, so one helper decides for all.
-- Needs luac (5.4) on PATH, like the rest of the suite needs lua.
local ADDONS = { "AuroEngine", "AuroFrames", "AuroBars", "AuroTips", "AuroClick", "AuroMaps", "AuroPanel", "AuroChat",
    "AuroBags", "AuroPlates", "AuroMeter", "AuroAlts" }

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

local function run(command)
    local pipe = assert(io.popen(command .. " 2>&1"))
    local output = pipe:read("a")
    local ok = pipe:close()
    return ok, output
end

local probeOk = run("luac -v")
assert(probeOk, "luac is not on PATH")

local problems = {}
local checked = 0
for _, addon in ipairs(ADDONS) do
    for _, path in ipairs(tocFiles(addon)) do
        checked = checked + 1
        local ok, listing = run('luac -l -p "' .. path .. '"')
        if not ok then
            problems[#problems + 1] = path .. " does not compile: " .. listing
        else
            for line, name in listing:gmatch("%[(%d+)%]%s+SETTABUP%s+[^\n]-; _ENV \"([^\"]+)\"") do
                if not allowedGlobals[addon][name] then
                    problems[#problems + 1] = path .. ":" .. line .. " writes the global " .. name
                end
            end
        end
        local file = assert(io.open(path, "rb"))
        local source = file:read("a")
        file:close()
        local number = 0
        for text in (source .. "\n"):gmatch("([^\n]*)\n") do
            number = number + 1
            local code = text:gsub("%-%-.*$", "")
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
                if code:find("GameFont", 1, true) then
                    problems[#problems + 1] = path .. ":" .. number .. " uses a GameFont object; use engine.Media"
                end
            end
        end
    end
end

if #problems > 0 then
    error("lint found problems:\n  " .. table.concat(problems, "\n  "), 0)
end
print("AuroUI: lint passed for " .. checked .. " files (compile, globals, restricted values, engine look)")

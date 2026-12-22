-- Every game event, C_ function and frame method AuroUI's code names exists on
-- the real Forever client (dev/client-api.txt, from Blizzard's own interface
-- code). The mock client accepts any method, so this is what catches a
-- misspelled or retail-only name before it reaches the game.
local tool = assert(loadfile("dev/tools/client-api.lua"))("module")

-- The check must find each kind of mistake, and only those, in a sample.
local problems = tool.check({ ["AuroSample/Core.lua"] = table.concat({
    "handle:RegisterEvent('PLAYER_ENTERING_WORLD', fn) -- not 'PLAYER_IN_A_COMMENT'",
    "handle:RegisterEvent('PLAYER_ENTERING_WORLDS', fn)",
    "local handlers = {",
    "    BAG_UPDATE_DELAYED = fn,",
    "    BAG_UPDATE_DELAID = fn,",
    "}",
    "function sample:OwnMethod() end",
    "sample:OwnMethod() frame:SetPoint('CENTER') frame:SetPiont('CENTER')",
    "C_Item.GetItemInfo(1) C_Item.GetItemInfos(1)",
}, "\n") })
local found = table.concat(problems, "\n")
assert(#problems == 4, "expected four problems in the sample, found:\n" .. found)
for _, expected in ipairs({ "Core.lua:2 uses the event PLAYER_ENTERING_WORLDS", "Core.lua:5 uses the event BAG_UPDATE_DELAID",
    "Core.lua:8 uses the method SetPiont", "Core.lua:9 uses the client function C_Item.GetItemInfos" }) do
    assert(found:find(expected, 1, true), expected .. " is not in:\n" .. found)
end

local count, client
problems, count, client = tool.check()
assert(#problems == 0, "misspelled, not on Forever, or defined in Blizzard's own Lua. In the last case refresh the list\n"
    .. "with two commands (top of dev/tools/client-api.lua); a new file of ours needs git add first:\n"
    .. table.concat(problems, "\n"))
assert(count > 300, "only " .. count .. " names were checked")
print("AuroUI: " .. count .. " events, client functions and methods exist on Forever " .. client)

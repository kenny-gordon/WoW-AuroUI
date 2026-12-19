-- The combat lockdown mock (support/lockdown.lua) blocks what the client
-- blocks, and only that, so the suites can trust it.
-- Usage: lua dev/tests/lockdown.lua
local client = dofile("dev/tests/support/client.lua")
local env = setmetatable({}, { __index = _G })
local combat = false
env.InCombatLockdown = function() return combat end
client.install(env)
local lockdown = client.lockdown
-- Errors instead of ending the run, so the checks below can see each block.
lockdown.strict = false

local function blocked(fn)
    local ok, failure = pcall(fn)
    return not ok and tostring(failure):find("ADDON_ACTION_BLOCKED", 1, true) ~= nil
end

local holder = env.CreateFrame("Frame", "TestHolder", env.UIParent)
local button = env.CreateFrame("Button", "TestButton", holder, "SecureActionButtonTemplate")
local plain = env.CreateFrame("Frame", "TestPlain", env.UIParent)
local loose = env.CreateFrame("Frame", "TestLoose", env.UIParent)

-- Out of combat everything is allowed.
button:SetPoint("CENTER")
holder:Hide()
holder:Show()
button:SetAttribute("type", "spell")
assert(lockdown:IsProtected(button) and lockdown:IsProtected(holder), "a secure button and its holder are protected")
assert(not lockdown:IsProtected(plain), "a plain frame is not protected")
assert(lockdown:IsProtected(env.UIParent), "UIParent holds the holder, so it is protected too")

combat = true
-- The secure button and the frame holding it are locked.
for _, method in ipairs({ "Show", "Hide", "SetPoint", "ClearAllPoints", "SetSize", "SetScale", "SetAttribute" }) do
    assert(blocked(function() button[method](button, "CENTER") end), "button " .. method .. " was not blocked")
end
assert(blocked(function() holder:Hide() end), "the holder of a secure button hid in combat")
assert(blocked(function() holder:SetPoint("TOP") end), "the holder of a secure button moved in combat")
assert(blocked(function() button:SetParent(plain) end), "a secure button changed parent in combat")
assert(blocked(function() env.RegisterStateDriver(button, "visibility", "show") end), "a state driver was set")
-- Plain frames, alpha and text are free.
plain:SetPoint("TOP")
plain:Hide()
plain:Show()
plain:SetSize(10, 10)
holder:SetAlpha(0.5)
-- Bag item buttons cannot be made in combat.
assert(blocked(function() env.CreateFrame("Button", nil, plain, "ContainerFrameItemButtonTemplate") end))
-- Blizzard's own secure code may do anything.
lockdown:AsBlizzard(function()
    button:Hide()
    button:Show()
    holder:SetPoint("BOTTOM")
end)
assert(lockdown:Combat(), "AsBlizzard left the lock off")
combat = false

-- Moving the button out frees its old holder.
button:SetParent(loose)
assert(not lockdown:IsProtected(holder) and lockdown:IsProtected(loose), "protection did not follow the button")
combat = true
holder:SetPoint("LEFT")
assert(blocked(function() loose:Hide() end))
combat = false

-- Group headers update their buttons as secure code, in combat too.
local roster = {}
env.groupRoster = roster
local header = env.CreateFrame("Frame", "TestParty", env.UIParent, "SecureGroupHeaderTemplate")
header:SetAttribute("showParty", true)
header:SetAttribute("template", "SecureUnitButtonTemplate")
combat = true
roster[1] = "party1"
header:Update()
assert(header:GetAttribute("child1"), "the header made no button")
assert(blocked(function() header:SetAttribute("showRaid", true) end), "insecure code changed a header")
combat = false

print("Lockdown mock: protected frames and their holders refuse changes in combat, plain frames and "
    .. "Blizzard's secure code do not, bag item buttons wait for the end of combat passed")

-- Opens Blizzard's windows from the panel without running their code as ours.
--
-- An addon that calls ToggleCharacter, or :Click() on a micro button, runs
-- Blizzard's window code as addon code, in or out of combat. What that code
-- touches stays marked until the next reload: the professions book redraws
-- every action bar, the character window moves the frames round them. In the
-- next fight the client then blocks those bars and their cooldowns.
--
-- So one secure button lies over whatever the pointer is on (a readout or a
-- menu row) and clicks Blizzard's own button for the player. It stands at
-- screen coordinates and is never anchored to the panel or its menu: that
-- would lock them in combat. It is away while in combat.
local _, panel = ...

local Opener = {}
panel.Opener = Opener

local MOUSE = { LeftButton = "1", RightButton = "2" }
local button

-- Blizzard's button behind a frame or a dotted global name, or nil.
local function resolve(target)
    if type(target) == "string" then
        local value = _G
        for part in target:gmatch("[^%.]+") do value = type(value) == "table" and value[part] or nil end
        target = value
    end
    if type(target) ~= "table" or type(target.Click) ~= "function" then return end
    if target.IsForbidden and target:IsForbidden() then return end
    return target
end

-- Over the region, in UIParent's coordinates.
local function place(region)
    local left, bottom, width, height = region:GetRect()
    if not left then return false end
    local scale = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
    button:ClearAllPoints()
    button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
    button:SetSize(width * scale, height * scale)
    button:SetFrameStrata(region:GetFrameStrata())
    button:SetFrameLevel(region:GetFrameLevel() + 10)
    return true
end

local function ensure()
    if button then return end
    button = CreateFrame("Button", "AuroPanelOpener", UIParent, "SecureActionButtonTemplate")
    button:Hide()
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetScript("OnLeave", function() Opener:Disarm(true) end)
    button:SetScript("PostClick", function()
        if Opener.clicked then Opener.clicked() end
    end)
    -- Fires just before the lockdown, so the button can still be hidden.
    button:RegisterEvent("PLAYER_REGEN_DISABLED")
    button:SetScript("OnEvent", function() Opener:Disarm() end)
    Opener.button = button
end

-- Lays the button over region. targets: Blizzard's button per mouse button
-- (LeftButton, RightButton; right does the same as left when not given).
-- left() runs when the pointer leaves, clicked() after a click.
function Opener:Arm(region, targets, left, clicked)
    if InCombatLockdown() then return false end
    ensure()
    self:Disarm()
    local main = resolve(targets.LeftButton)
    if not main or not place(region) then return false end
    for mouse, suffix in pairs(MOUSE) do
        button:SetAttribute("*type" .. suffix, "click")
        button:SetAttribute("*clickbutton" .. suffix, targets[mouse] and resolve(targets[mouse]) or main)
    end
    self.region, self.left, self.clicked = region, left, clicked
    button:Show()
    return true
end

-- Whether the button lies over region: the pointer left it only for the button.
function Opener:Covers(region)
    return self.region ~= nil and self.region == region
end

-- Takes the button away. gone: the pointer left, so region's leave runs too.
function Opener:Disarm(gone)
    if not self.region then return end
    local left = self.left
    self.region, self.left, self.clicked = nil, nil, nil
    if not InCombatLockdown() then button:Hide() end
    if gone and left then left() end
end

-- After the panel moved its readouts.
function Opener:Follow()
    if self.region and not InCombatLockdown() and not place(self.region) then self:Disarm() end
end

-- A click that reached the readout or row itself: the button was not there.
function Opener.Refuse()
    if InCombatLockdown() then return panel.Say("open that window after combat, or use its key binding.") end
    panel.Say("that window could not be opened from here. Use its key binding.")
end

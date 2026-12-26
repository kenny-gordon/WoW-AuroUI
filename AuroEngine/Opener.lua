-- Opens Blizzard's windows from AuroUI without running their code as ours.
--
-- An addon that calls ToggleCharacter, or :Click() on a micro button, runs
-- Blizzard's window code as addon code, in or out of combat. What that code
-- touches stays marked until the next reload: the professions book redraws
-- every action bar, the character window moves the frames round them. In the
-- next fight the client then blocks those bars and their cooldowns.
--
-- So one secure button lies over whatever the pointer is on (an Info Panel
-- readout, the minimap's zone text) and clicks Blizzard's own button for the
-- player. It stands at screen coordinates and is never anchored to what it
-- covers: that would lock the frame in combat. It is away while in combat,
-- and comes back afterwards if the pointer is still on the same frame.
local _, engine = ...
local unpack = unpack or table.unpack

local Opener = {}
engine.Opener = Opener

local MOUSE = { LeftButton = "1", RightButton = "2" }
local button
local watched = setmetatable({}, { __mode = "k" })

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

-- The layer above each one. The button goes a whole layer up, not just some
-- levels: a click raises Blizzard's minimap over everything else in its layer
-- without changing the level GetFrameLevel gives, and the button would lie
-- under the icon it is there to cover.
local ABOVE = { BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG", DIALOG = "FULLSCREEN",
    FULLSCREEN = "FULLSCREEN_DIALOG", FULLSCREEN_DIALOG = "TOOLTIP" }

-- Over the region, in UIParent's coordinates.
local function place(region)
    local left, bottom, width, height = region:GetRect()
    if not left then return false end
    local scale = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
    button:ClearAllPoints()
    button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
    button:SetSize(width * scale, height * scale)
    local strata = region:GetFrameStrata()
    local above = ABOVE[strata]
    button:SetFrameStrata(above or strata)
    -- Lowest in the layer above, so what stands there over the region stays on top.
    button:SetFrameLevel(above and 1 or region:GetFrameLevel() + 10)
    return true
end

local function ensure()
    if button then return end
    button = CreateFrame("Button", "AuroEngineOpener", UIParent, "SecureActionButtonTemplate")
    button:Hide()
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetScript("OnEnter", function()
        if Opener.entered then Opener.entered() end
    end)
    button:SetScript("OnLeave", function() Opener:Disarm(true) end)
    button:SetScript("PostClick", function()
        if Opener.clicked then Opener.clicked() end
    end)
    -- Combat start fires just before the lockdown, so the button can still be hidden.
    button:RegisterEvent("PLAYER_REGEN_DISABLED")
    button:RegisterEvent("PLAYER_REGEN_ENABLED")
    button:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            local waiting = Opener.region and Opener.armed
            Opener:Disarm()
            Opener.waiting = waiting or nil
            return
        end
        local waiting = Opener.waiting
        Opener.waiting = nil
        if waiting and waiting[1]:IsVisible() and waiting[1]:IsMouseOver() then Opener:Arm(unpack(waiting, 1, 5)) end
    end)
    Opener.button = button
end

-- Lays the button over region. targets: Blizzard's button per mouse button
-- (LeftButton, RightButton; right does the same as left when not given).
-- left() runs when the pointer leaves or region hides, clicked() after a
-- click. A region whose own leave script cannot ask Covers passes entered(),
-- which puts its hover look back once the button is under the pointer.
function Opener:Arm(region, targets, left, clicked, entered)
    if InCombatLockdown() then
        self.waiting = { region, targets, left, clicked, entered }
        return false
    end
    ensure()
    self.waiting = nil
    self:Disarm()
    local main = resolve(targets.LeftButton)
    if not main or not place(region) then return false end
    for mouse, suffix in pairs(MOUSE) do
        button:SetAttribute("*type" .. suffix, "click")
        button:SetAttribute("*clickbutton" .. suffix, targets[mouse] and resolve(targets[mouse]) or main)
    end
    if not watched[region] then
        watched[region] = true
        region:HookScript("OnHide", function(hidden)
            if Opener:Covers(hidden) then Opener:Disarm(true) end
        end)
    end
    self.region, self.left, self.clicked, self.entered = region, left, clicked, entered
    self.armed = { region, targets, left, clicked, entered }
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
    self.region, self.left, self.clicked, self.entered, self.armed = nil, nil, nil, nil, nil
    if not InCombatLockdown() then button:Hide() end
    if gone and left then left() end
end

-- After the covered region moved.
function Opener:Follow()
    if self.region and not InCombatLockdown() and not place(self.region) then self:Disarm() end
end

-- A click that reached the region itself: the button was not there, or under it.
function Opener.Refuse(say)
    if InCombatLockdown() then return say("that opens after combat.") end
    engine.Log:Once("warn", "AuroEngine", "opener.missed", "A click missed the secure button ("
        .. (Opener.region and "it was under the pointer's frame" or "it was not shown") .. ").")
    say("that click did not get through. Move the pointer away and back, then click again.")
end

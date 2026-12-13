-- Out-of-combat fader (ElvUI's smart fade, SUF's combat fader): the player
-- and pet frames, and optionally the focus frame, fade to a chosen opacity
-- while nothing needs them. They come back in combat, with a target, while
-- casting, when hurt (if health is readable), while hovered and while the
-- layout editor is open. Event-driven: no timer runs.
--
-- Group fading (M5f, its own switch): the party, raid and main tank grids,
-- their pets included, fade by the same rules. Hovering any cell brings the
-- whole grid back. Range fading stays under it: the fader sets each cell's
-- base opacity, and an out-of-range member dims below that. Opacity is not
-- protected, so cells fade and come back in combat too.
local _, frames = ...
local engine = AuroEngine
local UnitFrame = engine.UnitFrame

local driver = CreateFrame("Frame")
local EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD" }
local PLAYER_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED" }

local function casting()
    for _, api in ipairs({ UnitCastingInfo, UnitChannelInfo }) do
        if type(api) == "function" then
            local ok, name = pcall(api, "player")
            if ok and (engine.IsSecret(name) or name ~= nil) then return true end
        end
    end
    return false
end

-- Forever hides the player's health in combat, but combat already brings
-- the frames back; out of combat it is readable.
local function hurt()
    local ok, current, maximum = pcall(function() return UnitHealth("player"), UnitHealthMax("player") end)
    current, maximum = ok and engine.SafeNumber(current), ok and engine.SafeNumber(maximum)
    return current ~= nil and maximum ~= nil and current < maximum
end

function frames:IsBusy()
    if InCombatLockdown() or engine.Layout:IsUnlocked() then return true end
    local ok, target = pcall(UnitExists, "target")
    if ok and (engine.IsSecret(target) or target) then return true end
    return casting() or hurt()
end

local function hovered(frame)
    return frame:IsShown() and frame.IsMouseOver and frame:IsMouseOver() and true or false
end

local FADE_GRIDS = { "party", "raid", "maintank" }

-- Every cell a grid has made, pets included.
local function eachCell(grid, fn)
    for _, header in pairs(grid.headers) do
        if header then
            for _, cell in ipairs(header.cells or {}) do fn(cell) end
        end
    end
end

local function gridHovered(grid)
    local found = false
    eachCell(grid, function(cell)
        if not found and UnitFrame:IsActive(cell) and hovered(cell) then found = true end
    end)
    return found
end

-- The opacity each solo frame and grid should have now (nil: not faded).
function frames:UpdateFader()
    local db = self.db
    local fader = db and self.handle and self.handle:IsEnabled() and db.fader
    local busy
    for unit, frame in pairs(self.created) do
        local alpha
        local wanted = fader and fader.enabled and (unit == "player" or unit == "pet" or (unit == "focus" and fader.focus))
        if wanted and UnitFrame:IsActive(frame) then
            if busy == nil then busy = self:IsBusy() end
            if not busy and not hovered(frame) then alpha = fader.alpha / 100 end
        end
        UnitFrame:SetBaseAlpha(frame, alpha)
    end
    for _, unit in ipairs(FADE_GRIDS) do
        local grid = self.grids and self.grids[unit]
        if grid then
            local alpha
            if fader and fader.groups and grid.active then
                if busy == nil then busy = self:IsBusy() end
                if not busy and not gridHovered(grid) then alpha = fader.alpha / 100 end
            end
            eachCell(grid, function(cell) UnitFrame:SetBaseAlpha(cell, alpha) end)
        end
    end
end

-- Listens only while the fader is on.
function frames:ApplyFader()
    driver:UnregisterAllEvents()
    local fader = self.db and self.db.fader
    if fader and (fader.enabled or fader.groups) and self.handle:IsEnabled() then
        for _, event in ipairs(EVENTS) do driver:RegisterEvent(event) end
        for _, event in ipairs(PLAYER_EVENTS) do pcall(driver.RegisterUnitEvent, driver, event, "player") end
    end
    self:UpdateFader()
end

driver:SetScript("OnEvent", function() frames:UpdateFader() end)
engine:On("LayoutUnlocked", function() frames:UpdateFader() end)

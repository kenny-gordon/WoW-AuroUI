-- AuroBars' fading (M7 step 3): each bar, the status bars, the micro menu
-- and the bag bar can fade to an opacity while nothing needs them:
--   - always shown (the default), on mouseover, in combat or on mouseover,
--     with a target (or in combat, or on mouseover), or a custom macro
--     condition that shows the bar;
--   - a faded opacity per bar, shared fade-in and fade-out times and a delay
--     before fading out;
--   - something on the cursor shows every bar at once, and the combat and
--     target rules show theirs at once too.
-- Fading changes opacity only, so a faded bar stays clickable and bound, and
-- it works in combat. The driver runs only while a fade moves or the pointer
-- is over a bar, and sleeps when everything settles.
--
-- AuroFrames' fader stays its own: its rules are about unit frames (health,
-- casting), these are about bars.
local addonName, bars = ...
local engine = AuroEngine
local SafeNumber, IsSecret = engine.SafeNumber, engine.IsSecret

bars.FADE_MODES = {
    { value = "never", label = "Always shown" },
    { value = "mouseover", label = "On mouseover" },
    { value = "combat", label = "In combat or on mouseover" },
    { value = "target", label = "With a target, in combat or on mouseover" },
    { value = "custom", label = "Custom condition" },
}

local POLL = 0.1
local states = {}     -- key -> { alpha, hover, leaveAt }
local dimmed = {}     -- key -> true while its own opacity is below 100%
local hooked = setmetatable({}, { __mode = "k" })
local driver = CreateFrame("Frame")
local running = false
local now = 0
local pollIn = 0

local function cursorBusy()
    if type(GetCursorInfo) ~= "function" then return false end
    local ok, kind = pcall(GetCursorInfo)
    return ok and kind ~= nil
end

local function hasTarget()
    local ok, exists = pcall(UnitExists, "target")
    return ok and (IsSecret(exists) or exists == true)
end

-- A custom condition shows the bar when it reads "show" (or anything but
-- "fade" and "hide").
local function conditionShows(condition)
    if type(condition) ~= "string" or condition:match("^%s*$") or type(SecureCmdOptionParse) ~= "function" then
        return false
    end
    local ok, result = pcall(SecureCmdOptionParse, condition)
    if not ok or IsSecret(result) or result == nil then return false end
    return result ~= "" and result ~= "fade" and result ~= "hide"
end

-- A group's fade mode. Blizzard's layouts (Classic, Modern) always show the
-- micro menu and bag bar, as Blizzard's own do; their Fade setting stays
-- saved for Aurochs.
local MENUS = { micro = true, bags = true }
function bars:FadeMode(key)
    local cfg = self:ConfigOf(key)
    if not cfg then return "never" end
    if MENUS[key] and engine.Layout:IsBlizzard() then return "never" end
    return cfg.fade or "never"
end

-- The opacity a group wants now, and whether it should get there at once.
local function wanted(key, state)
    local cfg = bars:ConfigOf(key)
    local mode = bars:FadeMode(key)
    if mode == "never" then return 1, true end
    if engine.Layout:IsUnlocked() or cursorBusy() then return 1, true end
    if state.hover then return 1, false end
    local combat = InCombatLockdown()
    if (mode == "combat" or mode == "target") and combat then return 1, true end
    if mode == "target" and hasTarget() then return 1, true end
    if mode == "custom" and conditionShows(cfg.fadeCondition) then return 1, true end
    return math.max(0, math.min(SafeNumber(cfg.fadeAlpha, 0), 100)) / 100, false
end

local function frameOf(key) return bars:FrameOf(key) end

-- A bar's own opacity (BAR-16); fading multiplies it.
local function baseAlpha(key)
    local cfg = bars:ConfigOf(key)
    return math.max(0, math.min(SafeNumber(cfg and cfg.alpha, 100), 100)) / 100
end
bars.BaseAlpha = function(_, key) return baseAlpha(key) end

local function step(key, state, elapsed)
    local frame = frameOf(key)
    if not frame then return false end
    local target, instant = wanted(key, state)
    local alpha = state.alpha
    if target >= alpha then
        state.leaveAt = nil
        if instant or bars.db.fadeIn <= 0 then
            alpha = target
        else
            alpha = math.min(target, alpha + elapsed / bars.db.fadeIn)
        end
    else
        -- Fading out waits for the delay after the reason to show went away.
        state.leaveAt = state.leaveAt or (now + bars.db.fadeDelay)
        if now >= state.leaveAt then
            if bars.db.fadeOut <= 0 then
                alpha = target
            else
                alpha = math.max(target, alpha - elapsed / bars.db.fadeOut)
            end
        end
    end
    if alpha ~= state.alpha then
        state.alpha = alpha
        frame:SetAlpha(alpha * baseAlpha(key))
    end
    return alpha ~= target or state.hover
end

local function onUpdate(_, elapsed)
    now = now + elapsed
    pollIn = pollIn - elapsed
    local poll = pollIn <= 0
    if poll then pollIn = POLL end
    local busy = false
    for key, state in pairs(states) do
        -- The pointer left: buttons report each leave, the frame says if it is still over the bar.
        if state.hover and poll then
            local frame = frameOf(key)
            if not (frame and frame:IsShown() and frame:IsMouseOver()) then state.hover = false end
        end
        if step(key, state, elapsed) then busy = true end
    end
    if not busy then
        running = false
        driver:SetScript("OnUpdate", nil)
    end
end

local function wake()
    if running then return end
    running = true
    pollIn = 0
    driver:SetScript("OnUpdate", onUpdate)
end
bars.WakeFade = function() wake() end
bars.IsFadeRunning = function() return running end

-- Something under a group reports the pointer.
function bars:OnHover(key, on)
    local state = states[key]
    if not state then return end
    if on then state.hover = true end
    wake()
end

local function hook(frame, key)
    if hooked[frame] or type(frame.HookScript) ~= "function" then return end
    hooked[frame] = key
    frame:HookScript("OnEnter", function() bars:OnHover(hooked[frame], true) end)
    frame:HookScript("OnLeave", function() bars:OnHover(hooked[frame], false) end)
end

-- The buttons of a group: a bar's, the menus' Blizzard children.
local function hoverTargets(key)
    local bar = bars.list[key]
    if bar then return bar.buttons end
    local menu = bars.menus and bars.menus[key]
    local frame = menu and menu.frame
    if frame and type(frame.GetChildren) == "function" then return { frame:GetChildren() } end
    return {}
end

-- The groups that fade now, out of combat after every layout pass.
function bars:ApplyFade()
    if not self.db then return end
    local own = self.active and not self.released
    local keep = {}
    if own then
        for _, spec in ipairs(self.SPECS) do
            local bar = self.list[spec.key]
            if bar and bar.adopted then keep[spec.key] = true end
        end
        for key in pairs(self.extras) do
            if self:IsShownBar(key) then keep[key] = true end
        end
    end
    for key in pairs(states) do
        local cfg = self:ConfigOf(key)
        if not keep[key] or not cfg or self:FadeMode(key) == "never" then
            local frame = frameOf(key)
            if frame then frame:SetAlpha(keep[key] and baseAlpha(key) or 1) end
            states[key] = nil
        end
    end
    for key in pairs(keep) do
        local cfg = self:ConfigOf(key)
        local frame = frameOf(key)
        if cfg and self:FadeMode(key) ~= "never" then
            if not states[key] then states[key] = { alpha = 1 } end
            if frame then frame:SetAlpha(states[key].alpha * baseAlpha(key)) end
            for _, target in ipairs(hoverTargets(key)) do hook(target, key) end
        elseif frame then
            frame:SetAlpha(baseAlpha(key))
        end
        dimmed[key] = baseAlpha(key) < 1 or nil
    end
    -- Released or hidden groups lose their own opacity.
    for key in pairs(dimmed) do
        if not keep[key] then
            local frame = frameOf(key)
            if frame then frame:SetAlpha(1) end
            dimmed[key] = nil
        end
    end
    wake()
end

-- Combat, the target, the cursor or modifiers changed: every group looks again.
function bars:RefreshFade()
    if next(states) then wake() end
end

bars.FadeState = function(_, key) return states[key] end

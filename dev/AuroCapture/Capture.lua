-- AuroCapture: a development tool for the layouts work (Docs/Reviews/Layouts-2026-12.md).
-- It records where frames sit on screen, so AuroUI's Aurochs layout can copy
-- EverSuit's, and Classic and Modern can copy the places Blizzard computes at
-- runtime (party, raid, bosses). It reads only; it never moves, shows or hides
-- anything, and is never shipped.
--
-- Best taken with a layout editor open, so every frame shows, group previews included:
--   EverSuit: /ever unlock (or /ef unlock party, /ef unlock raid), then /aurocapture ever
--   Blizzard: open Edit Mode on Classic or Modern, then /aurocapture classic (or modern)
--   AuroUI:   /auro unlock, then /aurocapture auro, to compare with the others
--
--   /aurocapture <label>   record every frame of interest under <label>
--   /aurocapture list      list saved captures
--   /aurocapture clear     forget them all
--
-- Captures are saved in WTF/.../SavedVariables/AuroCapture.lua at logout or /reload.

AuroCaptureDB = AuroCaptureDB or {}

-- Blizzard frames worth recording, when they exist.
local BLIZZARD = {
    "PlayerFrame", "TargetFrame", "TargetFrameToT", "FocusFrame", "FocusFrameToT", "PetFrame",
    "PartyFrame", "CompactPartyFrame", "CompactRaidFrameContainer", "CompactRaidFrameManager",
    "BossTargetFrameContainer", "Boss1TargetFrame", "ArenaEnemyFramesContainer",
    "PlayerCastingBarFrame", "MirrorTimerContainer",
    "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft",
    "MultiBar5", "MultiBar6", "MultiBar7", "StanceBar", "PetActionBar", "PossessActionBar",
    "MicroMenuContainer", "MicroMenu", "BagsBar", "MainMenuBarBackpackButton",
    "StatusTrackingBarManager", "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer",
    "MinimapCluster", "Minimap", "ChatFrame1", "GeneralDockManager", "BuffFrame", "DebuffFrame",
    "ObjectiveTrackerFrame", "DurabilityFrame", "VehicleSeatIndicator", "GameTooltipDefaultContainer",
    "ExtraAbilityContainer", "TalkingHeadFrame", "LootFrame", "UIWidgetTopCenterContainerFrame",
}
local PREFIXES = { "Ever", "Auro" }

-- Forever hides some frames' geometry behind restricted ("secret") values; those
-- frames are counted and skipped, never read.
local secretSkipped = 0
local function secret(value)
    return type(issecretvalue) == "function" and issecretvalue(value) or false
end

local function readRect(frame)
    local left, bottom, width, height = frame:GetRect()
    if not left then return nil end
    local scale, parentScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    for _, value in ipairs({ left, bottom, width, height, scale, parentScale }) do
        if secret(value) then
            secretSkipped = secretSkipped + 1
            return nil
        end
    end
    -- Into UIParent units, whatever the frame's own scale.
    local ratio = scale / parentScale
    return {
        left = left * ratio, bottom = bottom * ratio, width = width * ratio, height = height * ratio,
        shown = frame:IsVisible() and true or false,
        strata = frame:GetFrameStrata(),
    }
end

local function rectOf(frame)
    local ok, rect = pcall(readRect, frame)
    if ok then return rect end
    secretSkipped = secretSkipped + 1
    return nil
end

local function wanted(name)
    if type(name) ~= "string" then return false end
    for _, prefix in ipairs(PREFIXES) do
        if name:sub(1, #prefix) == prefix then return true end
    end
    return false
end

local function unitOf(frame)
    local ok, unit = pcall(frame.GetAttribute, frame, "unit")
    return ok and type(unit) == "string" and unit or nil
end

local function capture(label)
    local result = {
        when = date("%Y-%m-%d %H:%M:%S"),
        screen = { width = UIParent:GetWidth(), height = UIParent:GetHeight(), scale = UIParent:GetEffectiveScale() },
        resolution = GetCVar and GetCVar("gxWindowedResolution") or nil,
        frames = {},
        units = {},
        movers = {},
    }
    -- The Edit Mode layout in use, by name (Modern, Classic or one of your own).
    local manager = rawget(_G, "EditModeManagerFrame")
    if manager and manager.GetActiveLayoutInfo then
        local ok, info = pcall(manager.GetActiveLayoutInfo, manager)
        if ok and type(info) == "table" then result.editMode = info.layoutName end
    end
    local count = 0
    secretSkipped = 0
    for _, name in ipairs(BLIZZARD) do
        local frame = _G[name]
        if type(frame) == "table" and frame.GetRect then
            result.frames[name] = rectOf(frame)
            count = count + 1
        end
    end
    -- Named frames of EverSuit and AuroUI, and every frame that shows a unit.
    -- One frame at a time, protected: a frame the client restricts is skipped, not fatal.
    local function visit(frame)
        local ok, name = pcall(frame.GetName, frame)
        name = ok and name or nil
        if wanted(name) and not result.frames[name] then
            local rect = rectOf(frame)
            if rect and rect.shown then
                result.frames[name] = rect
                count = count + 1
            end
        end
        -- Layout editor movers, which cover every movable frame and show group previews
        -- out of a group: EverSuit's (/ever unlock; /ef unlock party|raid) carry a label and a
        -- size readout, AuroUI's (/auro unlock) their entry.
        local labelText = type(frame.label) == "table" and frame.label.GetText and frame.label:GetText()
        if labelText and (frame.size or frame.entry) and frame:IsVisible() then
            local rect = rectOf(frame)
            if rect then
                local id = type(frame.entry) == "table" and frame.entry.id or labelText
                rect.label = labelText
                result.movers[id] = rect
                count = count + 1
            end
        end
        local unit = unitOf(frame)
        if unit and frame:IsVisible() then
            local rect = rectOf(frame)
            if rect then
                rect.name, rect.unit = name, unit
                result.units[#result.units + 1] = rect
                count = count + 1
            end
        end
    end
    local frame = EnumerateFrames()
    while frame do
        if not pcall(visit, frame) then secretSkipped = secretSkipped + 1 end
        frame = EnumerateFrames(frame)
    end
    AuroCaptureDB[label] = result
    result.skipped = secretSkipped
    print(("AuroCapture: saved %d frames as '%s' (%d hidden by the client, skipped). /reload or log out to "
        .. "write them to disk."):format(count, label, secretSkipped))
end

SLASH_AUROCAPTURE1 = "/aurocapture"
SlashCmdList.AUROCAPTURE = function(message)
    local label = (message or ""):match("^%s*(.-)%s*$")
    if label == "" then
        print("AuroCapture: /aurocapture <label> records frame positions; list; clear.")
    elseif label == "list" then
        for name, entry in pairs(AuroCaptureDB) do
            print(("AuroCapture: %s (%s)"):format(name, entry.when or "?"))
        end
    elseif label == "clear" then
        AuroCaptureDB = {}
        print("AuroCapture: cleared.")
    elseif InCombatLockdown() then
        print("AuroCapture: wait until combat ends.")
    else
        capture(label)
    end
end

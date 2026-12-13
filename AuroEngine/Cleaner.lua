-- Cleaner: hides Blizzard frames a module replaces and restores them, working,
-- when it turns off. Modules ask for groups ("player", "buffs", ...); a frame
-- stays hidden while any module wants it hidden.
--
-- Names are globals or dotted paths from one (MinimapCluster.Tracking), for
-- the parts Blizzard keeps only as fields of another frame.
--
-- Rules (see Docs/Reviews/M4-Engine-Blizzard.md):
--   * Nothing is ever written to a Blizzard frame: no fields, no replaced
--     methods, no hooks. All state lives in the tables below.
--   * Every group has one strategy, and both are reversible:
--       park     reparent to a hidden frame; events untouched (the default).
--       silence  park, and unregister only the group's listed events,
--                recording which were registered; restore replays them.
--     UnregisterAllEvents is never used: it cannot be undone.
--   * Changes wait for combat to end. Unit frames come back while Blizzard's
--     Edit Mode is open, so it can move them.
local _, engine = ...
local Cleaner = {}
engine.Cleaner = Cleaner

local UNIT = true
-- name list, strategy, whether Edit Mode shows them, and what the strategy is for.
Cleaner.groups = {
    player       = { names = { "PlayerFrame" }, unit = UNIT },
    target       = { names = { "TargetFrame" }, unit = UNIT },
    targettarget = { names = { "TargetFrameToT" }, unit = UNIT },
    focus        = { names = { "FocusFrame" }, unit = UNIT },
    focustarget  = { names = { "FocusFrameToT" }, unit = UNIT },
    pet          = { names = { "PetFrame" }, unit = UNIT },
    boss         = { names = { "BossTargetFrameContainer", "Boss1TargetFrame", "Boss2TargetFrame",
                       "Boss3TargetFrame", "Boss4TargetFrame", "Boss5TargetFrame" }, unit = UNIT },
    party        = { names = { "PartyFrame", "CompactPartyFrame" }, unit = UNIT },
    raid         = { names = { "CompactRaidFrameContainer" }, unit = UNIT },
    castbar      = { names = { "PlayerCastingBarFrame", "CastingBarFrame" }, unit = UNIT },
    -- Breath, fatigue and feign death timers; they keep their events.
    mirrorTimers = { names = { "MirrorTimerContainer", "MirrorTimer1", "MirrorTimer2", "MirrorTimer3" } },
    -- Keeps its events, so it comes back working.
    raidManager  = { names = { "CompactRaidFrameManager" } },
    -- Hidden aura frames that kept running their own updates raised "secret
    -- number" errors blamed on the addon that hid them (EverSuit 0.4.0).
    buffs        = { names = { "BuffFrame", "DebuffFrame" }, strategy = "silence",
                     events = { "UNIT_AURA", "GROUP_ROSTER_UPDATE", "PLAYER_SPECIALIZATION_CHANGED",
                         "PLAYER_ENTERING_WORLD", "PLAYER_IN_COMBAT_CHANGED", "WEAPON_ENCHANT_CHANGED",
                         "WEAPON_SLOT_CHANGED" } },
    bars         = { names = { "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight",
                       "MultiBarLeft", "MultiBarRight", "MultiBar5", "MultiBar6", "MultiBar7", "StanceBar",
                       "PetActionBar" } },
    bags         = { names = { "BagsBar", "MicroMenu" } },
    -- Experience, reputation and honor; they keep their events.
    status       = { names = { "StatusTrackingBarManager", "MainStatusTrackingBarContainer",
                       "SecondaryStatusTrackingBarContainer" } },
    containerFrames = { names = { "ContainerFrame1", "ContainerFrame2", "ContainerFrame3", "ContainerFrame4",
                       "ContainerFrame5", "ContainerFrame6", "ContainerFrame7", "ContainerFrame8",
                       "ContainerFrame9", "ContainerFrame10", "ContainerFrame11", "ContainerFrame12",
                       "ContainerFrame13", "ContainerFrameCombinedBags", "ContainerFrameContainer",
                       "ContainerFrameSettingsDropdown" } },
    -- Minimap parts AuroMaps replaces (Docs/Reviews/M9-AuroMaps.md). Frames only:
    -- art textures stay with AuroMaps. Classic-era names first, Forever's after.
    minimapZoom       = { names = { "MinimapZoomIn", "MinimapZoomOut", "Minimap.ZoomIn", "Minimap.ZoomOut",
                            "Minimap.ZoomHitArea" } },
    minimapWorldMap   = { names = { "MiniMapWorldMapButton" } },
    minimapTracking   = { names = { "MiniMapTracking", "MinimapCluster.Tracking", "MinimapCluster.TrackingFrame" } },
    minimapCalendar   = { names = { "GameTimeFrame", "MinimapCluster.GameTimeFrame" } },
    -- Forever's day and night badge (Blizzard_Minimap\Camelot).
    minimapDiel       = { names = { "MinimapCluster.DielFrame" } },
    minimapClock      = { names = { "TimeManagerClockButton" } },
    minimapZone       = { names = { "MinimapZoneTextButton", "MinimapCluster.ZoneTextButton" } },
    minimapCoords     = { names = { "MinimapCluster.MinimapContainer.PlayerCoords" } },
    minimapDifficulty = { names = { "MiniMapInstanceDifficulty", "GuildInstanceDifficulty", "MiniMapChallengeMode",
                            "MinimapCluster.InstanceDifficulty" } },
    compartment       = { names = { "AddonCompartmentFrame" } },
}

-- Never parked, whatever a group lists: every other minimap part lives on them.
Cleaner.never = { Minimap = true, MinimapCluster = true }

-- A global, or a dotted path of fields from one; nil unless it is a region.
-- Blizzard's parentKey children are plain fields, so they are read raw.
local function resolve(name)
    local object, first = nil, true
    for part in name:gmatch("[^%.]+") do
        if first then
            object, first = _G[part], false
        elseif type(object) == "table" then
            object = rawget(object, part)
        else
            return nil
        end
    end
    if type(object) ~= "table" or type(object.GetParent) ~= "function" then return nil end
    return object
end
Cleaner.Resolve = resolve

-- Frames that stay visible when only their parent frame is hidden: they are
-- lifted onto UIParent and put back on restore.
local children = { TargetFrameToT = "TargetFrame", FocusFrameToT = "FocusFrame" }
local childrenOf = {}
for child, parent in pairs(children) do
    childrenOf[parent] = childrenOf[parent] or {}
    table.insert(childrenOf[parent], child)
end

local groupOf = {}
for group, info in pairs(Cleaner.groups) do
    info.strategy = info.strategy or "park"
    for _, name in ipairs(info.names) do
        assert(not Cleaner.never[name], "AuroEngine: the Cleaner never parks " .. name .. ".")
        groupOf[name] = group
    end
end

local hidden = CreateFrame("Frame")
hidden:Hide()
Cleaner.hiddenParent = hidden

local requests = {}                                  -- group -> owner -> true
local state = setmetatable({}, { __mode = "k" })     -- frame -> { parent, where, events }
local editMode = false

local function wanted(name)
    local group = groupOf[name]
    if not group or not next(requests[group] or {}) then return false end
    if editMode and Cleaner.groups[group].unit then return false end
    return true
end

local function where(name)
    if wanted(name) then return "hidden" end
    local parent = children[name]
    if parent and wanted(parent) and resolve(parent) then return "lifted" end
    return "native"
end

local function record(frame, events)
    local list = {}
    for _, event in ipairs(events) do
        local ok, registered, unit1, unit2 = pcall(frame.IsEventRegistered, frame, event)
        if ok and registered and not engine.IsSecret(registered) then
            list[#list + 1] = { event, engine.SafeString(unit1), engine.SafeString(unit2) }
            frame:UnregisterEvent(event)
        end
    end
    return list
end

local function replay(frame, list)
    for _, entry in ipairs(list or {}) do
        local event, unit1, unit2 = entry[1], entry[2], entry[3]
        if unit1 and frame.RegisterUnitEvent then
            frame:RegisterUnitEvent(event, unit1, unit2)
        else
            frame:RegisterEvent(event)
        end
    end
end

local function apply(name)
    local frame = resolve(name)
    if not frame then return end
    local target = where(name)
    local current = state[frame]
    if (current and current.where or "native") == target then return end
    if frame.IsForbidden and frame:IsForbidden() then
        engine.Log:Write("warn", "AuroEngine", "cleaner", name .. " is forbidden on this client; left as it is.")
        return
    end
    current = current or { parent = frame:GetParent(), where = "native" }
    state[frame] = current
    local info = Cleaner.groups[groupOf[name]]
    if current.where == "hidden" then replay(frame, current.events); current.events = nil end
    if target == "hidden" then
        if info.strategy == "silence" then current.events = record(frame, info.events) end
        frame:SetParent(hidden)
    elseif target == "lifted" then
        frame:SetParent(UIParent)
    else
        frame:SetParent(current.parent)
    end
    current.where = target
    for _, child in ipairs(childrenOf[name] or {}) do Cleaner:Apply(child) end
end

-- Brings one frame in line with the requests, now or after combat.
function Cleaner:Apply(name)
    if not resolve(name) then return false end
    return engine:WhenSafe("AuroEngine:cleaner:" .. name, function()
        engine:Protect("AuroEngine", "cleaner", apply, name)
    end)
end

local function applyGroup(group)
    local found = {}
    for _, name in ipairs(Cleaner.groups[group].names) do
        if resolve(name) then
            found[#found + 1] = name
            Cleaner:Apply(name)
        end
    end
    return found
end

local function checkGroup(owner, group)
    assert(type(owner) == "string" and owner ~= "", "AuroEngine: a Cleaner owner is required.")
    assert(Cleaner.groups[group], "AuroEngine: unknown Cleaner group: " .. tostring(group))
end

-- Hides a group for owner. Returns the frame names found on this client.
function Cleaner:Hide(owner, group)
    checkGroup(owner, group)
    requests[group] = requests[group] or {}
    requests[group][owner] = true
    return applyGroup(group)
end

-- Withdraws owner's request; the group comes back once no owner wants it hidden.
function Cleaner:Restore(owner, group)
    checkGroup(owner, group)
    if requests[group] then requests[group][owner] = nil end
    return applyGroup(group)
end

-- Restores everything owner hid (the engine calls it when a module turns off).
function Cleaner:ReleaseOwner(owner)
    for group, owners in pairs(requests) do
        if owners[owner] then self:Restore(owner, group) end
    end
end

function Cleaner:IsRequested(group)
    return next(requests[group] or {}) ~= nil
end

function Cleaner:IsHidden(name)
    local frame = resolve(name)
    local current = frame and state[frame]
    return current ~= nil and current.where == "hidden"
end

-- The parent Blizzard gave a frame, for modules that measure native frames.
function Cleaner:GetNativeParent(frame)
    local current = state[frame]
    if current then return current.parent end
    return frame:GetParent()
end

function Cleaner:SetEditMode(active)
    active = not not active
    if editMode == active then return end
    editMode = active
    for group, info in pairs(self.groups) do
        if info.unit and self:IsRequested(group) then applyGroup(group) end
    end
end

-- One row per group for /auro probe: strategy, owners, and each frame's state.
function Cleaner:Describe()
    local rows = {}
    for group, info in pairs(self.groups) do
        local owners, frames = {}, {}
        for owner in pairs(requests[group] or {}) do owners[#owners + 1] = owner end
        table.sort(owners)
        for _, name in ipairs(info.names) do
            local frame = resolve(name)
            local current = frame and state[frame]
            frames[#frames + 1] = { name = name, exists = frame ~= nil,
                where = frame and (current and current.where or "native") or nil }
        end
        rows[#rows + 1] = { group = group, strategy = info.strategy, owners = owners, frames = frames }
    end
    table.sort(rows, function(a, b) return a.group < b.group end)
    return rows
end

-- Load-on-demand Blizzard frames (raid frames, the raid manager) appear late.
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("ADDON_LOADED")
watcher:SetScript("OnEvent", function()
    for group in pairs(requests) do
        if Cleaner:IsRequested(group) then applyGroup(group) end
    end
end)

-- Module handle helpers: released automatically when the module turns off.
local Handle = engine.ModuleHandle
function Handle:HideBlizzard(group) return Cleaner:Hide(self.name, group) end
function Handle:RestoreBlizzard(group) return Cleaner:Restore(self.name, group) end

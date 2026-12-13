-- The unit buttons AuroClick binds, and where they come from (EverClick's
-- Core.lua and Integration.lua):
--   auroui    AuroEngine's click-frame registry (AuroFrames);
--   blizzard  Blizzard's unit frames, by name and through Blizzard's own
--             unit frame setup functions;
--   standard  the ClickCastFrames table oUF and many addons fill;
--   header    ClickCastHeader registrations (Header.lua);
--   Grid2, oUF, ElvUI, Cell  their published frame lists;
--   explicit  AuroClick:RegisterFrame from another addon.
-- Frames are never guessed: nothing else is scanned. A frame can be excluded
-- by name; excluded frames keep their own clicks.
local addonName, click = ...
local engine = AuroEngine

click.frames = setmetatable({}, { __mode = "k" })  -- frame -> true
local sources = setmetatable({}, { __mode = "k" }) -- frame -> { source = true }
local standard = setmetatable({}, { __mode = "k" }) -- frames taken from ClickCastFrames
local listed = setmetatable({}, { __mode = "k" })   -- frame -> addon list source
click.sources = sources

click.SOURCE_LABELS = { auroui = "AuroUI", blizzard = "Blizzard", standard = "ClickCastFrames",
    header = "ClickCastHeader", explicit = "Addon", Grid2 = "Grid2", oUF = "oUF", ElvUI = "ElvUI", Cell = "Cell" }

local function changed()
    if click.ready and not click.discovering then click:Apply() end
end

function click:AddFrame(frame, source)
    if not self:Eligible(frame) then return false end
    source = source or "explicit"
    sources[frame] = sources[frame] or {}
    sources[frame][source] = true
    if self.frames[frame] then return true end
    self.frames[frame] = true
    changed()
    return true
end

function click:RemoveFrame(frame, source)
    local owners = sources[frame]
    if not owners then return false end
    owners[source or "explicit"] = nil
    if next(owners) then return true end
    sources[frame] = nil
    self.frames[frame] = nil
    changed()
    return true
end

-- For other addons: AuroClick:RegisterFrame(frame) / :UnregisterFrame(frame).
function click:RegisterFrame(frame) return self:AddFrame(frame, "explicit") end
function click:UnregisterFrame(frame) return self:RemoveFrame(frame, "explicit") end

local function frameName(frame)
    if not frame.GetName then return nil end
    local ok, name = pcall(frame.GetName, frame)
    if ok and type(name) == "string" and not engine.IsSecret(name) then return name end
end
click.FrameName = function(_, frame) return frameName(frame) end

function click:IsExcluded(frame)
    local name = frameName(frame)
    return name ~= nil and self.db ~= nil and self.db.excluded[name] == true
end

-- Saves an exclusion by frame name. Returns ok, message.
function click:SetExcluded(name, excluded)
    if type(name) ~= "string" or not name:find("%S") then return false, "Only named frames can be excluded." end
    self.db.excluded[name] = excluded and true or nil
    self:Apply()
    return true, (excluded and "Excluded " or "Included ") .. name .. (InCombatLockdown() and " after combat." or ".")
end

-- { frame, name, sources = { label, ... }, excluded } sorted by name.
function click:FrameList()
    local list = {}
    for frame in pairs(self.frames) do
        local from = {}
        for source in pairs(sources[frame] or {}) do from[#from + 1] = self.SOURCE_LABELS[source] or source end
        table.sort(from)
        local name = frameName(frame)
        list[#list + 1] = { frame = frame, name = name or "(unnamed unit button)", named = name ~= nil,
            sources = from, excluded = self:IsExcluded(frame) }
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

function click:CountBySource()
    local counts = {}
    for frame in pairs(self.frames) do
        for source in pairs(sources[frame] or {}) do counts[source] = (counts[source] or 0) + 1 end
    end
    return counts
end

-- AuroEngine's registry -------------------------------------------------------------------------

engine:On("ClickFrameRegistered", function(frame) click:AddFrame(frame, "auroui") end)
engine:On("ClickFrameUnregistered", function(frame) click:RemoveFrame(frame, "auroui") end)
-- Frames registered before AuroClick loaded.
engine.ClickFrames:Each(function(frame) click:AddFrame(frame, "auroui") end)

-- Blizzard's unit frames ------------------------------------------------------------------------

local function blizzard(frame)
    if not click:Eligible(frame) then return end
    local ok, unit = pcall(frame.GetAttribute, frame, "unit")
    if not ok or engine.IsSecret(unit) or type(unit) ~= "string" or unit == "" then return end
    click:AddFrame(frame, "blizzard")
end

local BLIZZARD_PATTERNS = { "^PartyMemberFrame%d+$", "^PartyMemberFrame%d+PetFrame$", "^PartyFrameMemberFrame%d+$",
    "^Boss%d+TargetFrame$", "^ArenaEnemyFrame%d+$", "^ArenaEnemyFrame%d+PetFrame$", "^CompactRaidFrame%d+$",
    "^CompactRaidGroup%d+Member%d+$", "^CompactRaidGroup%d+Pet%d+$", "^CompactPartyFrameMember%d+$",
    "^CompactPartyFramePet%d+$", "^CompactArenaFrameMember%d+$" }
local BLIZZARD_NAMES = { PlayerFrame = true, TargetFrame = true, FocusFrame = true, PetFrame = true,
    TargetFrameToT = true, FocusFrameToT = true }

function click.IsBlizzardName(name)
    if type(name) ~= "string" then return false end
    if BLIZZARD_NAMES[name] then return true end
    for _, pattern in ipairs(BLIZZARD_PATTERNS) do
        if name:match(pattern) then return true end
    end
    return false
end

-- A Blizzard unit frame set up after discovery (a new raid member).
local function blizzardHook(frame)
    if not click.Usable(frame) then return end
    local name = frameName(frame)
    if not click.IsBlizzardName(name) then return end
    engine:WhenSafe(addonName .. ":blizzard:" .. name, function()
        if click.ready then blizzard(frame) end
    end)
end

local hooked = {}
local function installHooks()
    if type(hooksecurefunc) ~= "function" then return end
    for _, name in ipairs({ "UnitFrame_Initialize", "CompactUnitFrame_SetUnit", "CompactUnitFrame_SetUpFrame" }) do
        if not hooked[name] and type(_G[name]) == "function" then
            hooksecurefunc(name, blizzardHook)
            hooked[name] = true
        end
    end
    -- A change to Blizzard Click Casting pauses or resumes AuroClick.
    if type(C_ClickBindings) == "table" then
        for _, name in ipairs({ "SetProfileByInfo", "ResetCurrentProfile" }) do
            if not hooked[name] and type(C_ClickBindings[name]) == "function" then
                hooksecurefunc(C_ClickBindings, name, function()
                    if click.ready then click:CheckNative() end
                end)
                hooked[name] = true
            end
        end
    end
end

local function discoverBlizzard()
    for name in pairs(BLIZZARD_NAMES) do blizzard(_G[name]) end
    blizzard(_G.TargetFrameToTTarget)
    blizzard(_G.FocusFrameToTTarget)
    local party = _G.PartyFrame
    if type(party) == "table" and not (party.IsForbidden and party:IsForbidden()) then
        local pool = party.PartyMemberFramePool
        if type(pool) == "table" and type(pool.EnumerateActive) == "function" then
            for frame in pool:EnumerateActive() do blizzard(frame) end
        end
        for i = 1, 5 do
            blizzard(party["MemberFrame" .. i])
            blizzard(party["PartyMemberFrame" .. i])
        end
    end
    for i = 1, 5 do
        blizzard(_G["PartyMemberFrame" .. i])
        blizzard(_G["PartyMemberFrame" .. i .. "PetFrame"])
        blizzard(_G["PartyFrameMemberFrame" .. i])
        blizzard(_G["CompactPartyFrameMember" .. i])
        blizzard(_G["CompactPartyFramePet" .. i])
        blizzard(_G["CompactArenaFrameMember" .. i])
        blizzard(_G["Boss" .. i .. "TargetFrame"])
        blizzard(_G["ArenaEnemyFrame" .. i])
        blizzard(_G["ArenaEnemyFrame" .. i .. "PetFrame"])
    end
    for i = 1, 80 do blizzard(_G["CompactRaidFrame" .. i]) end
    for group = 1, 8 do
        local root = _G["CompactRaidGroup" .. group]
        for member = 1, 5 do
            blizzard(_G["CompactRaidGroup" .. group .. "Member" .. member])
            blizzard(_G["CompactRaidGroup" .. group .. "Pet" .. member])
            if type(root) == "table" and not (root.IsForbidden and root:IsForbidden()) then
                blizzard(root["member" .. member])
            end
        end
    end
end

-- ClickCastFrames -------------------------------------------------------------------------------
-- The established opt-in table. An existing table (Clique's) is left as it
-- is; without a metatable, new entries are seen at once, so a frame added just
-- before combat is bound before lockdown. Removals are polled every second.

if _G.ClickCastFrames == nil then _G.ClickCastFrames = {} end
do
    local registry = _G.ClickCastFrames
    if type(registry) == "table" and getmetatable(registry) == nil then
        setmetatable(registry, { __newindex = function(t, frame, enabled)
            rawset(t, frame, enabled)
            if enabled and click.ready and not standard[frame] and click:AddFrame(frame, "standard") then
                standard[frame] = true
            end
        end })
        click.ownsClickCastFrames = true
    end
end

local function collectLists()
    local candidates = {}
    local function collect(collection, source)
        if type(collection) ~= "table" then return end
        for _, frame in pairs(collection) do
            if click:Eligible(frame) and not frame.isNameplate then candidates[frame] = source end
        end
    end
    local grid = _G.Grid2Frame
    if type(grid) == "table" then collect(grid.registeredFrames, "Grid2") end
    local ouf = _G.oUF
    if type(ouf) == "table" then collect(ouf.objects, "oUF") end
    local elv = _G.ElvUI
    local core = type(elv) == "table" and elv[1]
    if type(core) == "table" and type(core.oUF) == "table" then collect(core.oUF.objects, "ElvUI") end
    local cell = _G.Cell
    if type(cell) == "table" and type(cell.funcs) == "table" and type(cell.funcs.IterateAllUnitButtons) == "function" then
        local ok, failure = pcall(cell.funcs.IterateAllUnitButtons, function(frame)
            if click:Eligible(frame) then candidates[frame] = "Cell" end
        end, false, false, false)
        if not ok then
            if not click.cellWarned then
                click.cellWarned = true
                engine.Log:Warn(addonName, "cell", "Cell's unit buttons could not be listed: " .. tostring(failure))
            end
            for frame, source in pairs(listed) do
                if source == "Cell" then candidates[frame] = source end
            end
        end
    end
    return candidates
end

-- One pass over ClickCastFrames and the addon lists. Returns true when the set changed.
function click:SyncStandard()
    local registry = _G.ClickCastFrames
    if type(registry) ~= "table" then
        if not self.registryWarned then
            self.registryWarned = true
            engine.Log:Warn(addonName, "registry", "ClickCastFrames is not a table; addons that use it are not bound.")
        end
        registry = {}
    end
    local before = self.discovering
    self.discovering = true
    local any = false
    for frame in pairs(standard) do
        if not registry[frame] or not self:Eligible(frame) then
            standard[frame] = nil
            self:RemoveFrame(frame, "standard")
            any = true
        end
    end
    for frame, enabled in pairs(registry) do
        if enabled and not standard[frame] and self:AddFrame(frame, "standard") then
            standard[frame], any = true, true
        end
    end
    local candidates = collectLists()
    for frame, source in pairs(listed) do
        if candidates[frame] ~= source then
            self:RemoveFrame(frame, source)
            listed[frame], any = nil, true
        end
    end
    for frame, source in pairs(candidates) do
        if listed[frame] ~= source and self:AddFrame(frame, source) then
            listed[frame], any = source, true
        end
    end
    self.discovering = before
    if any and not before then self:Apply() end
    return any
end

-- Everything at once: AuroEngine's registry, Blizzard's frames, the standard
-- table and the lists. Out of combat; secure frames are read only then.
function click:Discover()
    if not self.ready then return false end
    if InCombatLockdown() then
        engine:WhenSafe(addonName .. ":discover", function() click:Discover() end)
        return false
    end
    self.discovering = true
    engine.ClickFrames:Each(function(frame) click:AddFrame(frame, "auroui") end)
    discoverBlizzard()
    installHooks()
    self:SyncStandard()
    self.discovering = nil
    self:Apply()
    return true
end

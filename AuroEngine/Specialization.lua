-- Which talent group or specialization the player is using.
-- Forever exposes the modern specialization API alongside two
-- independent talent groups, and both groups can report the same
-- specialization, so the talent group is the key whenever there are two.
-- Missing talent data means "not loaded yet", never "no dual spec".
--
-- Forever 1.60 has no GetActiveTalentGroup, GetNumTalentGroups,
-- GetSpecialization or GetActiveSpecGroup globals (/auro probe, build 71542):
-- the number of groups is the GetNumSpecGroups global, the rest are
-- C_SpecializationInfo's.
local _, engine = ...
local Spec = {}
engine.Spec = Spec

local function global(name)
    local fn = _G[name]
    if type(fn) == "function" then return fn end
end
local function info(name)
    local api = _G.C_SpecializationInfo
    local fn = type(api) == "table" and api[name]
    if type(fn) == "function" then return fn end
end
Spec.API = {
    numGroups = function() return global("GetNumSpecGroups") end,
    activeGroup = function() return info("GetActiveSpecGroup") end,
    specialization = function() return info("GetSpecialization") end,
    specializationInfo = function() return info("GetSpecializationInfo") end,
    numSpecializations = function() return info("GetNumSpecializations") or global("GetNumSpecializations") end,
}

-- Calls one of Spec.API's functions (nil when this client has none).
local function call(name, ...)
    local fn = Spec.API[name]()
    if not fn then return end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end

local function index(value)
    if engine.IsSecret(value) then return end
    if type(value) == "number" and value > 0 and value < math.huge and value % 1 == 0 then return value end
end

local function talentGroup()
    return index(call("activeGroup"))
end

local function useTalentGroups()
    local count = index(call("numGroups"))
    return count and count > 1
end

local function safeName(value, fallback)
    if engine.IsSecret(value) then return fallback end
    if type(value) == "string" and value ~= "" then return value end
    return fallback
end

-- Returns key ("talent:1", "spec:65") and a label, or nil while talents load.
function Spec:Active()
    local group
    if useTalentGroups() then
        group = talentGroup()
        if group then return "talent:" .. group, "Talent group " .. group end
        return
    end
    local slot = index(call("specialization"))
    if slot then
        local id, name = call("specializationInfo", slot)
        if index(id) then return "spec:" .. id, safeName(name, "Specialization " .. slot) end
    end
    group = talentGroup()
    if group then return "talent:" .. group, "Talent group " .. group end
end

function Spec:Choices()
    local choices = {}
    if not useTalentGroups() then
        for slot = 1, index(call("numSpecializations")) or 0 do
            local id, name = call("specializationInfo", slot)
            if index(id) then
                choices[#choices + 1] = { value = "spec:" .. id, label = safeName(name, "Specialization " .. slot) }
            end
        end
    end
    if #choices == 0 and talentGroup() then
        for group = 1, index(call("numGroups")) or 2 do
            choices[#choices + 1] = { value = "talent:" .. group, label = "Talent group " .. group }
        end
    end
    local key, label = self:Active()
    local found = false
    for _, choice in ipairs(choices) do
        if choice.value == key then found = true; break end
    end
    if key and not found then choices[#choices + 1] = { value = key, label = label } end
    return choices
end

function Spec:Refresh()
    local key, label = self:Active()
    if key and key ~= self.key then
        self.key, self.label = key, label
        engine:Fire("SpecChanged", key, label)
        if engine.loggedIn then engine:SyncDualSpec() end
    end
end

local events = CreateFrame("Frame")
-- Not every event exists on every client; registering an unknown one errors.
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_TALENT_UPDATE", "PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED",
    "TRAIT_CONFIG_UPDATED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_SPECIALIZATION_CHANGED" and unit and unit ~= "player" then return end
    Spec:Refresh()
end)

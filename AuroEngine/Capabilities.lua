-- Capabilities (ENG-07): modules that could build the same thing (party
-- frames, raid frames) declare it with a weight, and only the owner builds it.
--
--   engine:RegisterModule("AuroFrames", { provides = { partyFrames = 100 }, ... })
--   if engine:OwnsCapability("AuroFrames", "partyFrames") then ... end
--
-- Only running modules count, so turning the owner off hands the capability
-- to the next provider. CapabilityChanged(capability, owner, previous) fires
-- when the owner changes (names, or nil when nobody provides it).
local _, engine = ...

local owners = {}

-- The running module with the highest weight; equal weights go to the first
-- name in alphabetical order, so the result never depends on load order.
function engine:GetProvider(capability)
    local winner, best
    for _, module in ipairs(self:GetModules()) do
        local weight = module.active and module.options.provides and module.options.provides[capability]
        if weight and (not best or weight > best or (weight == best and module.name < winner.name)) then
            winner, best = module, weight
        end
    end
    return winner
end

function engine:OwnsCapability(name, capability)
    local owner = self:GetProvider(capability)
    return owner ~= nil and owner.name == name
end

-- Every capability any module declares, sorted.
function engine:GetCapabilities()
    local seen, list = {}, {}
    for _, module in ipairs(self:GetModules()) do
        for capability in pairs(module.options.provides or {}) do
            if not seen[capability] then
                seen[capability] = true
                list[#list + 1] = capability
            end
        end
    end
    table.sort(list)
    return list
end

local function reconcile()
    for _, capability in ipairs(engine:GetCapabilities()) do
        local owner = engine:GetProvider(capability)
        local name = owner and owner.name
        if owners[capability] ~= name then
            local previous = owners[capability]
            owners[capability] = name
            -- The first owner at login follows from the modules that started.
            if previous or not engine.startingModules then
                engine.Log:Action("AuroEngine", "capability", capability .. ": " .. (name or "nobody")
                    .. (previous and (" (was " .. previous .. ")") or ""))
            end
            engine:Fire("CapabilityChanged", capability, name, previous)
        end
    end
end

engine:On("ModuleEnabled", reconcile)
engine:On("ModuleDisabled", reconcile)
engine:On("ModuleFailed", reconcile)

function engine.ModuleHandle:OwnsCapability(capability)
    return engine:OwnsCapability(self.name, capability)
end

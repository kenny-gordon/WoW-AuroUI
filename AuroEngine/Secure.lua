local _, engine = ...
local pending, order = {}, {}

function engine:WhenSafe(key, work)
    assert(type(key) == "string" and key ~= "", "AuroEngine: a work key is required.")
    assert(type(work) == "function", "AuroEngine: safe work must be a function.")
    if not InCombatLockdown() then
        if pending[key] then
            pending[key] = nil
            for i, queued in ipairs(order) do
                if queued == key then table.remove(order, i); break end
            end
            self:UpdateCombatEvent()
        end
        work()
        return true
    end
    if not pending[key] then order[#order + 1] = key end
    pending[key] = work
    self:UpdateCombatEvent()
    return false
end

-- Drops queued work for key (a module turning off takes its work with it).
function engine:CancelSafe(key)
    if not pending[key] then return end
    pending[key] = nil
    for i, queued in ipairs(order) do
        if queued == key then table.remove(order, i); break end
    end
    self:UpdateCombatEvent()
end

function engine:HasSafeWork()
    return #order > 0
end

-- Changes waiting for combat to end (the settings footer shows the count).
function engine:CountPendingSafe()
    return #order
end

function engine:RunSafeWork()
    local failures = {}
    while #order > 0 and not InCombatLockdown() do
        local key = table.remove(order, 1)
        local work = pending[key]
        pending[key] = nil
        local ok, failure = xpcall(work, function(err) return err end)
        if not ok then
            failures[#failures + 1] = { key = key, message = "AuroEngine: deferred work " .. key
                .. " failed: " .. tostring(failure) }
        end
    end
    self:UpdateCombatEvent()
    for _, failure in ipairs(failures) do
        self:ReportError(failure.key:match("^([^:]+)") or "AuroEngine", "deferred", failure.message)
    end
end

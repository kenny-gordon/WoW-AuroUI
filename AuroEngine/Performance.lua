-- /auro cpu (ENG-103): memory for AuroEngine and each loaded module, and CPU
-- time when the client's script profiler is on (/console scriptProfile 1, then
-- /reload). The profiler slows every addon, so it is turned off again when
-- measuring is done. /auro cpu reset starts a new measuring window.
local _, engine = ...
local Performance = {}
engine.Performance = Performance

-- The client keeps these globally or under C_AddOns, depending on the build.
local function call(name, ...)
    local fn = (C_AddOns and C_AddOns[name]) or _G[name]
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end

function Performance:ProfilingEnabled()
    local value = call("GetCVar", "scriptProfile")
    return value == "1" or value == 1
end

-- AuroEngine and every registered module whose addon is loaded.
function Performance:Names()
    local names, seen = { "AuroEngine" }, { AuroEngine = true }
    for _, module in ipairs(engine:GetModules()) do
        if not seen[module.name] and call("IsAddOnLoaded", module.name) then
            names[#names + 1] = module.name
            seen[module.name] = true
        end
    end
    return names
end

-- Rows of { name, memory (KB), cpu (ms) or nil }, heaviest first.
function Performance:Sample()
    call("UpdateAddOnMemoryUsage")
    local profiling = self:ProfilingEnabled()
    if profiling then call("UpdateAddOnCPUUsage") end
    local rows = {}
    for _, name in ipairs(self:Names()) do
        local memory = engine.SafeNumber(tonumber(call("GetAddOnMemoryUsage", name)), 0)
        local cpu = profiling and engine.SafeNumber(tonumber(call("GetAddOnCPUUsage", name))) or nil
        rows[#rows + 1] = { name = name, memory = memory, cpu = cpu }
    end
    table.sort(rows, function(a, b)
        if (a.cpu or 0) ~= (b.cpu or 0) then return (a.cpu or 0) > (b.cpu or 0) end
        if a.memory ~= b.memory then return a.memory > b.memory end
        return a.name < b.name
    end)
    return rows, profiling
end

function Performance:Reset()
    if not self:ProfilingEnabled() then
        return nil, "CPU profiling is off: /console scriptProfile 1, then /reload. Memory is always reported."
    end
    call("ResetCPUUsage")
    self.resetAt = GetTime()
    return true, "CPU counters reset. Play for a while (a fight is ideal), then /auro cpu."
end

-- The report as chat lines.
function Performance:Report()
    local rows, profiling = self:Sample()
    local lines, memory, cpu = {}, 0, 0
    local since = self.resetAt and string.format(" over the last %.0f s", GetTime() - self.resetAt) or " since login"
    lines[1] = "performance" .. (profiling and since or "") .. ":"
    for _, row in ipairs(rows) do
        memory, cpu = memory + row.memory, cpu + (row.cpu or 0)
        lines[#lines + 1] = string.format("  %s: %.0f KB", row.name, row.memory)
            .. (row.cpu and string.format(", %.0f ms CPU", row.cpu) or "")
    end
    lines[#lines + 1] = string.format("total %.0f KB", memory)
        .. (profiling and string.format(", %.0f ms CPU. /auro cpu reset starts a new window;"
            .. " /console scriptProfile 0 and /reload when done.", cpu)
            or ". CPU needs /console scriptProfile 1 and /reload (it slows every addon while on).")
    engine.Log:Action("AuroEngine", "performance", string.format("%d addons, %.0f KB%s", #rows, memory,
        profiling and string.format(", %.0f ms CPU", cpu) or ""))
    return lines, rows, profiling
end

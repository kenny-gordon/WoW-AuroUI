-- Runs a module's selfTest (the bug report's module check) and returns its lines as "level message".
return function(engine, name)
    local lines = {}
    for _, module in ipairs(engine:GetModules()) do
        if module.name == name then
            module.options.selfTest(function(level, message) lines[#lines + 1] = level .. " " .. message end)
        end
    end
    return table.concat(lines, "\n")
end
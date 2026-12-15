local _, engine = ...

-- Readability presets (ENG-94): Compact and Comfortable sizes in one step.
-- The engine knows no module's settings: each module lists its own sizes in
-- RegisterModule's readability field, and this file gathers them and applies
-- them through SetOption, so every value is checked and applied as if typed.
-- Comfortable is the out-of-box size, so the page starts there.
local Readability = { selected = "comfortable" }
engine.Readability = Readability

Readability.PRESETS = {
    { value = "comfortable", label = "Comfortable (default)" },
    { value = "compact", label = "Compact" },
}
local NAMES = { compact = true, comfortable = true }

-- Running, enabled modules that take part, in sidebar order.
function Readability:Participants()
    local list = {}
    for _, module in ipairs(engine:GetModules()) do
        if module.options.readability and module.status == "ready" and engine:IsModuleEnabled(module.name) then
            list[#list + 1] = module
        end
    end
    return list
end

function Readability:Summary(name)
    local parts = {}
    for _, module in ipairs(self:Participants()) do
        local summary = module.options.readability.summary
        local text = summary and summary[name]
        if text then parts[#parts + 1] = engine:ModuleTitle(module.name) .. " " .. text end
    end
    if #parts == 0 then return "No module that is on uses readability presets." end
    return table.concat(parts, "; ") .. ". Positions, colors, filters and modules that are off do not change."
end

-- Applies a preset to every participant. Returns the number of settings
-- changed, or nil and a reason.
function Readability:Apply(name)
    if not NAMES[name] then return nil, "Unknown readability preset: " .. tostring(name) .. "." end
    if InCombatLockdown() then return nil, "Apply a readability preset after combat." end
    local count, failures = 0, {}
    for _, module in ipairs(self:Participants()) do
        for key, value in pairs(module.options.readability[name]) do
            local ok, reason = engine:SetOption(module.name, key, value)
            if ok then count = count + 1 else failures[#failures + 1] = reason end
        end
    end
    for _, reason in ipairs(failures) do engine.Log:Warn("AuroEngine", "readability", reason) end
    engine.Log:Action("AuroEngine", "readability", "Applied the " .. name .. " preset: " .. count .. " sizes.")
    engine:RefreshOptions()
    return count
end

-- /auro report: every size a running module lists is one of its settings
-- and in range, in both presets. Returns the modules checked and problems.
function Readability:Check()
    local checked, problems = 0, {}
    for _, module in ipairs(engine:GetModules()) do
        local sizes = module.options.readability
        if sizes and module.status == "ready" then
            checked = checked + 1
            for _, other in ipairs({ { "compact", "comfortable" }, { "comfortable", "compact" } }) do
                for key, value in pairs(sizes[other[1]] or {}) do
                    local ok, reason = engine:CheckOptionValue(module.name, key, value)
                    if ok == nil then
                        problems[#problems + 1] = module.name .. " " .. other[1] .. ": " .. tostring(reason)
                    elseif (sizes[other[2]] or {})[key] == nil then
                        problems[#problems + 1] = module.name .. " " .. other[2] .. " has no " .. key .. "."
                    end
                end
            end
        end
    end
    return checked, problems
end

function engine:BuildReadabilitySettings()
    return {
        { type = "header", label = "Readability" },
        { type = "select", label = "Preset",
          description = "Choose a preset to see what it sets; nothing changes until you apply it.",
          choices = Readability.PRESETS,
          get = function() return Readability.selected end,
          set = function(value) Readability.selected = value; engine:RefreshOptions() end },
        { type = "note", label = "Preset sizes", text = function() return Readability:Summary(Readability.selected) end },
        { type = "button", label = "Apply preset", confirm = true,
          description = "Replace the listed sizes in the active profile, custom sizes included. Frames are not moved.",
          disabled = function() return InCombatLockdown() or #Readability:Participants() == 0 end,
          disabledReason = function()
              if InCombatLockdown() then return "apply a preset after combat" end
              return "no module that is on uses readability presets"
          end,
          action = function()
              local count, reason = Readability:Apply(Readability.selected)
              if count then
                  print("AuroUI: applied the " .. Readability.selected .. " preset (" .. count .. " sizes).")
              else
                  print("AuroUI: " .. reason)
              end
          end },
    }
end

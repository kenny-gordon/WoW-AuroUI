-- Local version check: every AuroUI addon in a release carries the engine's
-- version (TOC ## Version). A mismatch means a partial update, which is the
-- usual cause of "worked yesterday" bugs, so it is reported once at login.
local addonName, engine = ...
local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata

local function metadata(addon, field)
    if type(getMetadata) ~= "function" then return end
    local ok, value = pcall(getMetadata, addon, field)
    if ok and type(value) == "string" and value ~= "" then return value end
end

engine.version = metadata(addonName, "Version") or "unknown"

function engine:GetVersions()
    local list = { { name = addonName, version = self.version, matches = true } }
    for _, module in ipairs(self:GetModules()) do
        local version = metadata(module.name, "Version") or "unknown"
        list[#list + 1] = { name = module.name, version = version, matches = version == self.version }
    end
    return list
end

function engine:CheckVersions()
    local mismatched = {}
    for _, entry in ipairs(self:GetVersions()) do
        if not entry.matches then mismatched[#mismatched + 1] = entry.name .. " " .. entry.version end
    end
    if #mismatched > 0 then
        local message = "these addons do not match AuroEngine " .. self.version .. ": "
            .. table.concat(mismatched, ", ") .. ". Install them from the same release."
        self.Log:Warn(addonName, "version.mismatch", message)
        print("AuroUI: " .. message)
    end
    return mismatched
end

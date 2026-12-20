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

-- The release-build flag, the single source of truth for "is this a
-- release?": a release carries a plain x.y.z TOC version. Development builds
-- (0.1.0-dev) and builds with no version are not releases, so they neither
-- answer nor send version queries. Release packaging reads this pattern too.
engine.RELEASE_VERSION = "^%d+%.%d+%.%d+$"

function engine:IsReleaseBuild()
    return type(self.version) == "string" and self.version:match(self.RELEASE_VERSION) ~= nil
end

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

-- ENG-105: a newer-release notice. The engine answers other AuroUI users'
-- version queries and, shortly after login, asks its guild and group; a newer
-- release in a reply is shown once per session. /auro version notice turns
-- the notice off (answering stays on). Only release builds take part.
local ASK_DELAY = 20

function engine:VersionNoticeOn()
    return not (self.ace and self.ace.global.versionNotice == false)
end

function engine:OnPeerVersion(info)
    if type(info) ~= "table" or info.comparison ~= 1 or self.versionNoticed or not self:VersionNoticeOn() then
        return false
    end
    self.versionNoticed = true
    local message = "a newer AuroUI (" .. tostring(info.release) .. ") is out; you have " .. self.version
        .. ". /auro version notice turns this message off."
    self.Log:Action(addonName, "version.newer", message)
    print("AuroUI: " .. message)
    return true
end

function engine:StartVersionNotice()
    if not self:IsReleaseBuild() then return end
    if not self:AskVersions() or not self:VersionNoticeOn() or not C_Timer then return end
    C_Timer.After(ASK_DELAY, function()
        if type(IsInGuild) == "function" and IsInGuild() then self:AskVersions({ channel = "GUILD" }) end
        if type(IsInRaid) == "function" and IsInRaid() then
            self:AskVersions({ channel = "RAID" })
        elseif type(IsInGroup) == "function" and IsInGroup() then
            self:AskVersions({ channel = "PARTY" })
        end
    end)
end

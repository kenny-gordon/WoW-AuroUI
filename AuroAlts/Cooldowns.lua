-- Profession cooldowns (ALT-08): transmutes, Mooncloth and other recipes on a
-- timer. Each scan of a profession window records the recipes on cooldown
-- and when they are ready, per character; a recipe seen ready again keeps
-- its entry, marked ready. The Cooldowns tab lists them across the account,
-- and at login one chat line names the ones that came ready since.
local _, alts = ...
local Data = alts.Data

local function now() return time() end

-- seen: recipe name -> seconds left (0 when ready), from the scan of profession.
function Data.RecordCooldowns(char, profession, seen)
    if type(seen) ~= "table" then return end
    char.cooldowns = type(char.cooldowns) == "table" and char.cooldowns or {}
    local prof = char.professions and char.professions[profession]
    local learned = {}
    for _, recipe in pairs(prof and prof.recipes or {}) do
        if type(recipe) == "table" and type(recipe.name) == "string" then learned[recipe.name] = true end
    end
    -- Recipes this profession no longer has go.
    for name, cooldown in pairs(char.cooldowns) do
        if cooldown.profession == profession and not learned[name] then char.cooldowns[name] = nil end
    end
    local time0 = now()
    for name, seconds in pairs(seen) do
        local known = char.cooldowns[name]
        if seconds > 0 then
            local readyAt = math.floor(time0 + seconds)
            if not known or known.readyAt ~= readyAt then
                char.cooldowns[name] = { profession = profession, readyAt = readyAt }
            end
        elseif known then
            known.readyAt = math.min(known.readyAt, time0)
        end
    end
end

-- Every recorded cooldown in scope ({ key, data } per character), matching
-- filter: { name, profession, key, class, readyAt, left }.
function Data.Cooldowns(scope, filter, sort)
    local entries, time0 = {}, now()
    for _, owner in ipairs(scope) do
        for name, cooldown in pairs(owner.data.cooldowns or {}) do
            if Data.Matches(name, filter) or Data.Matches(cooldown.profession, filter)
                or Data.Matches(owner.key, filter) then
                entries[#entries + 1] = { name = name, profession = cooldown.profession, key = owner.key,
                    class = owner.data.class, readyAt = cooldown.readyAt, left = math.max(0, cooldown.readyAt - time0),
                    character = owner.key }
            end
        end
    end
    return Data.SortEntries(entries, sort)
end

-- The cooldowns ready now that have not been said yet, marked as said.
-- Returns { { name, key } }.
function Data.NewlyReady(data)
    local ready, time0 = {}, now()
    for key, char in pairs(data.chars) do
        if not Data.IsHidden(data, key) then
            for name, cooldown in pairs(char.cooldowns or {}) do
                if cooldown.readyAt <= time0 and cooldown.said ~= cooldown.readyAt then
                    cooldown.said = cooldown.readyAt
                    ready[#ready + 1] = { name = name, key = key }
                end
            end
        end
    end
    table.sort(ready, function(a, b)
        if a.key ~= b.key then return a.key < b.key end
        return a.name < b.name
    end)
    return ready
end

-- One chat line with the cooldowns that came ready, when the setting is on.
function alts.CooldownReminder()
    if not (alts.active and alts.data and alts.db and alts.db.cooldownReminder) then return 0 end
    local ready = Data.NewlyReady(alts.data)
    if #ready == 0 then return 0 end
    local parts = {}
    for i, entry in ipairs(ready) do
        if i > 6 then
            parts[#parts + 1] = (#ready - 6) .. " more"
            break
        end
        parts[#parts + 1] = entry.name .. " (" .. Data.ShortName(entry.key) .. ")"
    end
    print("AuroAlts: ready again: " .. table.concat(parts, ", ") .. ". /auro alts cooldowns lists them.")
    return #ready
end

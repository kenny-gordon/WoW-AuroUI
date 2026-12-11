local _, frames = ...
local isSecret = assert(LibStub("AuroClient-1.0").Secret.IsSecret)

local function usable(value, kind)
    return not isSecret(value) and type(value) == kind
end

local function healthColor(unit)
    local player = UnitIsPlayer(unit)
    if usable(player, "boolean") and player then
        local _, class = UnitClass(unit)
        if usable(class, "string") and RAID_CLASS_COLORS then
            local color = RAID_CLASS_COLORS[class]
            if color then return color.r, color.g, color.b end
        end
    end
    if type(UnitIsTapDenied) == "function" then
        local denied = UnitIsTapDenied(unit)
        if usable(denied, "boolean") and denied then return 0.5, 0.5, 0.5 end
    end
    local reaction = UnitReaction(unit, "player")
    if usable(reaction, "number") and FACTION_BAR_COLORS then
        local color = FACTION_BAR_COLORS[reaction]
        if color then return color.r, color.g, color.b end
    end
    return 0.2, 0.55, 0.25
end

local function powerColor(unit)
    local id, token = UnitPowerType(unit)
    if PowerBarColor then
        local color
        if usable(token, "string") then color = PowerBarColor[token] end
        if not color and usable(id, "number") then color = PowerBarColor[id] end
        if color then return color.r, color.g, color.b end
    end
    return 0.25, 0.45, 0.75
end

function frames:UpdateColors(frame)
    local r, g, b = healthColor(frame.unit)
    frame.health:SetStatusBarColor(r, g, b, 1)
    r, g, b = powerColor(frame.unit)
    frame.power:SetStatusBarColor(r, g, b, 1)
end

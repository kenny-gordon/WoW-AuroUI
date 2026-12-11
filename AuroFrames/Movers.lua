local addonName, frames = ...
local engine = AuroEngine
local movers, settings = {}, nil
local unlocked = false
local events = CreateFrame("Frame")

local function apply()
    frames:ApplyPositions(settings)
end

local function finishDrag(mover)
    if not mover.dragging then return end
    mover.dragging = false
    mover:StopMovingOrSizing()
    local x, y = mover:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    if not x or not y or not parentX or not parentY then
        error("AuroFrames: could not determine the mover position; settings were not changed.")
    end
    local ratio = mover:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local position = settings.positions[mover.unit]
    position.x, position.y = x * ratio - parentX, y * ratio - parentY
    frames:Position(mover, position)
    engine:WhenSafe(addonName .. ":layout", apply)
end

local function createMover(info)
    local mover = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
    mover.unit = info.unit
    mover:SetSize(200, 36)
    mover:SetFrameStrata("DIALOG")
    mover:SetMovable(true)
    mover:SetClampedToScreen(true)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    mover:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    mover:SetBackdropColor(0.1, 0.25, 0.4, 0.85)
    mover:SetBackdropBorderColor(0.5, 0.75, 1, 1)
    local label = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("CENTER")
    label:SetText(info.label or info.name)
    mover:SetScript("OnDragStart", function(self)
        if InCombatLockdown() or not unlocked or not settings.enabled then return end
        self.dragging = true
        self:StartMoving()
    end)
    mover:SetScript("OnDragStop", finishDrag)
    return mover
end

function frames:RefreshMovers()
    if not settings.enabled then unlocked = false end
    for _, info in ipairs(self.units) do
        local mover = movers[info.unit]
        if unlocked and settings.enabled and settings.units[info.unit].enabled and not InCombatLockdown() then
            if not mover then
                mover = createMover(info)
                movers[info.unit] = mover
            end
            local config = settings.units[info.unit]
            mover:SetSize(config.width, config.height)
            self:Position(mover, settings.positions[info.unit])
            mover:Show()
        elseif mover then
            finishDrag(mover)
            mover:Hide()
        end
    end
end

function frames:InitializeMovers(db)
    settings = db
end

function frames:AreMoversUnlocked()
    return unlocked
end

function frames:SetMoversUnlocked(value)
    if value and InCombatLockdown() then
        print("AuroFrames: movers cannot be unlocked during combat.")
        return
    end
    if value and not settings.enabled then
        print("AuroFrames: enable the preview before unlocking movers.")
        return
    end
    unlocked = value
    self:RefreshMovers()
    print("AuroFrames: movers " .. (value and "unlocked." or "locked."))
end

function frames:ResetPositions()
    for _, mover in pairs(movers) do finishDrag(mover) end
    for _, info in ipairs(self.units) do
        local position = settings.positions[info.unit]
        position.x, position.y = info.x, info.y
    end
    engine:WhenSafe(addonName .. ":layout", apply)
    self:RefreshMovers()
end

events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function()
    if settings then frames:RefreshMovers() end
end)

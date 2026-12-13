-- What each click does on the hovered unit, in its tooltip (EverClick's
-- Tooltip.lua): resolved as the secure attributes resolve it, reaction over
-- combat state over All units. The defaults and Do nothing are left out to
-- keep it short; unlearned spells and clicks Blizzard ignores are greyed.
-- Read-only, so it works in combat.
local addonName, click = ...
local engine = AuroEngine

local function reaction(unit)
    if type(unit) ~= "string" or engine.IsSecret(unit) then return nil end
    local okAttack, attack = pcall(UnitCanAttack, "player", unit)
    local okAssist, assist = pcall(UnitCanAssist, "player", unit)
    if not okAttack or not okAssist or engine.IsSecret(attack) or engine.IsSecret(assist) then return nil end
    if attack then return "hostile" end
    if assist then return "friendly" end
    return "neutral"
end

-- { { label, action, note, inactive } } for a unit, sorted like the editor.
function click:TooltipLines(unit, inCombat)
    local react = reaction(unit)
    if inCombat == nil then inCombat = InCombatLockdown() end
    local chosen, order = {}, {}
    local function take(set, note)
        for _, entry in ipairs(self:Entries(set)) do
            if not entry.isDefault then
                if not chosen[entry.combo] then order[#order + 1] = entry end
                chosen[entry.combo] = { entry = entry, note = note }
            end
        end
    end
    take("general")
    take(inCombat and "combat" or "ooc")
    if react == "friendly" or react == "hostile" then
        take(react)
    elseif react == nil then
        -- The reaction is unreadable: both reaction sets, labelled.
        take("friendly", "friendly")
        take("hostile", "hostile")
    end
    table.sort(order, function(a, b)
        if a.rank == b.rank then return a.combo < b.combo end
        return a.rank < b.rank
    end)
    local index, lines = self:KnownSpellIndex(), {}
    for _, first in ipairs(order) do
        local pick = chosen[first.combo]
        local action = pick.entry.action
        if action.type ~= "none" then
            local note, inactive = pick.note, false
            if action.type == "spell" and not self:SpellKnown(action.spell, index) then
                note, inactive = "not learned", true
            elseif self:IgnoredByBlizzard(first.combo, action, pick.entry.set) then
                note, inactive = "ignored by Blizzard", true
            end
            lines[#lines + 1] = { label = self:ComboLabel(first.combo), action = self:ActionLabel(action),
                note = note, inactive = inactive }
        end
    end
    return lines
end

local function managed(owner)
    local frame = owner
    for _ = 1, 4 do
        if not frame then return nil end
        if click.frames[frame] then return frame end
        local ok, parent = pcall(frame.GetParent, frame)
        frame = ok and parent or nil
    end
end

function click:DecorateTooltip(tooltip)
    if tooltip ~= GameTooltip or not self.db or not self.db.tooltip or not self:IsRunning() then return end
    local ok, owner = pcall(tooltip.GetOwner, tooltip)
    local frame = ok and owner and managed(owner)
    if not frame or self:IsExcluded(frame) then return end
    local okUnit, unit = pcall(frame.GetAttribute, frame, "unit")
    local lines = self:TooltipLines(okUnit and unit or nil)
    if #lines == 0 then return end
    local accent = engine.Skin and engine.Skin.colors and engine.Skin.colors.accent or { 0.2, 0.8, 1 }
    tooltip:AddLine("Click casting", accent[1], accent[2], accent[3])
    for _, line in ipairs(lines) do
        local text = line.action .. (line.note and (" (" .. line.note .. ")") or "")
        if line.inactive then
            tooltip:AddDoubleLine(line.label, text, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5)
        else
            tooltip:AddDoubleLine(line.label, text, 0.85, 0.85, 0.85, 1, 1, 1)
        end
    end
    if tooltip:IsShown() then tooltip:Show() end
end

-- Forever builds unit tooltips from tooltip data; older clients fire OnTooltipSetUnit.
local installed
function click:InstallTooltip()
    if installed then return end
    installed = true
    local function run(tooltip)
        local ok, failure = pcall(click.DecorateTooltip, click, tooltip)
        if not ok and not click.tooltipFailed then
            click.tooltipFailed = true
            engine.Log:Warn(addonName, "tooltip", "Binding lines in tooltips failed: " .. tostring(failure))
        end
    end
    local processor, types = _G.TooltipDataProcessor, _G.Enum and _G.Enum.TooltipDataType
    if type(processor) == "table" and type(processor.AddTooltipPostCall) == "function" and types and types.Unit then
        processor.AddTooltipPostCall(types.Unit, run)
    elseif GameTooltip and GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetUnit") then
        GameTooltip:HookScript("OnTooltipSetUnit", run)
    elseif GameTooltip and hooksecurefunc then
        hooksecurefunc(GameTooltip, "SetUnit", run)
    end
end

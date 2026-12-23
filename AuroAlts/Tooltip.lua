-- Item tooltip lines (ALT-03, ALT-04): who holds the item and where, who can
-- craft it and whether the account has the materials, and for recipe items,
-- which characters can learn the recipe. Covers the hover tooltip and chat
-- links, through the client's tooltip data processor only: one post-call,
-- registered once, that does nothing while AuroAlts is off.
local _, alts = ...
local engine = AuroEngine
local Data = alts.Data
local Tooltip = {}
alts.Tooltip = Tooltip

local Skin = engine.Skin
local GREEN, YELLOW, GREY, MUTED = Skin:Hex("good"), Skin:Hex("caution"), Skin:Hex("dim"), "|cffa0a0a0"
local PLACES = { bags = "bags", bank = "bank", equipped = "worn", mail = "mail" }
-- "auto" shows details for up to three characters; Shift always shows them.
local COMPACT_LIMIT = 3

local function supported(tooltip)
    if tooltip == nil then return false end
    return tooltip == rawget(_G, "GameTooltip") or tooltip == rawget(_G, "ItemRefTooltip")
end

local function option(key)
    return not alts.db or alts.db[key] ~= false
end

local function shiftDown()
    local check = rawget(_G, "IsShiftKeyDown")
    return type(check) == "function" and rawequal(Data.Call(check), true)
end

-- A window about your characters' items (AuroAlts' own, or AuroBags' Other
-- characters) marks its rows fullAltCounts: there the tooltip lists every
-- character, whatever the settings say.
local function wantsAll(tooltip)
    local owner = tooltip.GetOwner and Data.Call(tooltip.GetOwner, tooltip)
    return not engine.IsSecret(owner) and type(owner) == "table" and rawequal(rawget(owner, "fullAltCounts"), true)
end

local function detailed(amount, state)
    if state.all or shiftDown() then return true end
    local mode = alts.db and alts.db.tooltipDetail or "auto"
    if mode == "full" then return true end
    if mode == "compact" then return false end
    return amount <= COMPACT_LIMIT
end

local function space(tooltip, state)
    if state.spaced then return end
    tooltip:AddLine(" ")
    state.spaced = true
end

local function addOwners(tooltip, owners, total, state)
    if #owners == 0 then return end
    space(tooltip, state)
    if not detailed(#owners, state) then
        tooltip:AddDoubleLine("Your characters", Data.Grouped(total) .. "  " .. MUTED .. "(" .. #owners
            .. " characters)|r", 0.7, 0.75, 0.85, 1, 0.82, 0)
        state.compact = true
        return
    end
    for _, owner in ipairs(owners) do
        local r, g, b = Data.ClassColor(owner.class)
        local parts = {}
        for _, where in ipairs(Data.LOCATIONS) do
            if owner[where] > 0 then parts[#parts + 1] = PLACES[where] .. " " .. owner[where] end
        end
        local detail = #parts == 1 and parts[1]:match("^(%a+)") or table.concat(parts, ", ")
        tooltip:AddDoubleLine(Data.ShortName(owner.key), owner.total .. "  " .. MUTED .. "(" .. detail .. ")|r",
            r, g, b, 1, 1, 1)
    end
    if #owners > 1 then tooltip:AddDoubleLine("Account total", Data.Grouped(total), 0.7, 0.75, 0.85, 1, 0.82, 0) end
end

local function addCrafters(tooltip, crafters, state)
    if #crafters == 0 then return end
    local names, recipe = {}, nil
    for _, crafter in ipairs(crafters) do
        local profession = crafter.profession ~= Data.UNSORTED and crafter.profession or nil
        names[#names + 1] = Data.ColoredName(crafter.key, crafter.class) .. (profession and (" (" .. profession .. ")") or "")
        local reagents = crafter.recipe and crafter.recipe.reagents
        if not recipe and type(reagents) == "table" and #reagents > 0 then recipe = crafter.recipe end
    end
    space(tooltip, state)
    tooltip:AddLine(YELLOW .. "Craftable by:|r " .. table.concat(names, ", "), 1, 1, 1, true)
    if not recipe then return end
    local makes, missing = Data.Materials(recipe, Data.Holdings(alts.data, true))
    if makes and makes > 0 then
        tooltip:AddLine(GREEN .. "Materials on the account for " .. makes .. (makes == 1 and " craft" or " crafts") .. "|r",
            1, 1, 1)
    elseif missing and #missing > 0 then
        local parts = {}
        for _, need in ipairs(missing) do parts[#parts + 1] = need.need .. " " .. Data.ReagentName(need) end
        tooltip:AddLine(MUTED .. "Missing for one craft: " .. table.concat(parts, ", ") .. "|r", 1, 1, 1, true)
    end
end

local function learnerText(learner, info)
    if learner.status == "known" then return GREY .. "Already known|r" end
    if learner.status == "learn" then
        return GREEN .. "Can learn|r" .. (learner.recorded and "" or (MUTED .. " (unchecked)|r"))
    end
    return YELLOW .. "Needs " .. info.skill .. "|r " .. MUTED .. "(has " .. learner.skill .. ")|r"
end

local function addLearners(tooltip, itemID, lines, state)
    if not Data.IsRecipeItem(itemID) then return end
    local info, known = Data.RecipeInfo(alts.data, itemID, lines)
    if not info then return end
    local learners = Data.Learners(alts.data, info, alts.CurrentKey(), known, true)
    space(tooltip, state)
    local need = (info.skill or 0) > 0 and (" " .. info.skill) or ""
    tooltip:AddLine(YELLOW .. "Recipe for " .. info.profession .. need .. "|r", 1, 1, 1)
    if #learners == 0 then
        tooltip:AddLine(MUTED .. "No character has " .. info.profession .. ".|r", 1, 1, 1)
        return
    end
    if not detailed(#learners, state) then
        local can, other = {}, 0
        for _, learner in ipairs(learners) do
            if learner.status == "learn" then
                can[#can + 1] = Data.ColoredName(learner.key, learner.class)
            else
                other = other + 1
            end
        end
        tooltip:AddLine(#can > 0 and (GREEN .. "Can learn now:|r " .. table.concat(can, ", "))
            or (MUTED .. "No character can learn it yet.|r"), 1, 1, 1, true)
        if other > 0 then tooltip:AddLine(MUTED .. other .. " more with " .. info.profession .. "|r", 1, 1, 1) end
        state.compact = true
        return
    end
    local unchecked = false
    for _, learner in ipairs(learners) do
        local r, g, b = Data.ClassColor(learner.class)
        tooltip:AddDoubleLine(Data.ShortName(learner.key), learnerText(learner, info), r, g, b, 1, 1, 1)
        unchecked = unchecked or (learner.status == "learn" and not learner.recorded)
    end
    if unchecked then
        tooltip:AddLine(MUTED .. "Unchecked: open " .. info.profession .. " on that character once so AuroAlts knows "
            .. "its recipes.|r", 1, 1, 1, true)
    end
end

-- lines: the tooltip's own text lines, when the client provides them.
function Tooltip.AddLines(tooltip, itemID, lines)
    if not alts.active or not alts.data or not supported(tooltip) then return false end
    if engine.IsSecret(itemID) or type(itemID) ~= "number" then return false end
    local state = { all = wantsAll(tooltip) }
    if not state.all and alts.db and alts.db.tooltipInCombat == false and rawequal(Data.Call(rawget(_G, "InCombatLockdown")), true) then
        return false
    end
    if option("tooltipLearners") then addLearners(tooltip, itemID, lines, state) end
    local owners, total, crafters = Data.ItemOwners(alts.data, itemID, state.all)
    if state.all or option("tooltipCounts") then addOwners(tooltip, owners, total, state) end
    if option("tooltipCrafters") then addCrafters(tooltip, crafters, state) end
    if state.compact then tooltip:AddLine(MUTED .. "Hold Shift for details.|r", 1, 1, 1) end
    return true
end

-- The text already on a tooltip, read before AuroAlts adds its own lines.
local function ownLines(tooltip)
    local name = tooltip.GetName and Data.Call(tooltip.GetName, tooltip)
    if engine.IsSecret(name) or type(name) ~= "string" or not tooltip.NumLines then return nil end
    local lines = {}
    for i = 1, engine.SafeNumber(Data.Call(tooltip.NumLines, tooltip), 0) do
        local left = rawget(_G, name .. "TextLeft" .. i)
        local value
        if type(left) == "table" and left.GetText then value = Data.Call(left.GetText, left) end
        -- Kept as read; parsing checks for restricted text.
        lines[i] = { leftText = value }
    end
    return lines
end

local function onItem(tooltip, data)
    if not alts.active or not engine.CanAccessTable(data) then return end
    local lines = data.lines
    if not engine.CanAccessTable(lines) then lines = ownLines(tooltip) end
    Tooltip.AddLines(tooltip, data.id, lines)
end
Tooltip.OnItem = onItem

-- Registers the post-call once; the client has no way to remove one, so it
-- stays and checks alts.active. False where the client has no processor.
function Tooltip.Install()
    if Tooltip.installed ~= nil then return Tooltip.installed end
    local processor, enum = rawget(_G, "TooltipDataProcessor"), rawget(_G, "Enum")
    local kinds = type(enum) == "table" and enum.TooltipDataType
    if type(processor) ~= "table" or type(processor.AddTooltipPostCall) ~= "function" or type(kinds) ~= "table"
        or kinds.Item == nil then
        Tooltip.installed = false
        return false
    end
    Tooltip.installed = pcall(processor.AddTooltipPostCall, kinds.Item, onItem) == true
    return Tooltip.installed
end

-- Pressing or releasing Shift redraws an item tooltip that is showing, so
-- the details appear without moving the mouse.
function Tooltip.OnModifier(key)
    if not alts.active or engine.IsSecret(key) or type(key) ~= "string" or not key:find("SHIFT", 1, true) then return end
    for _, name in ipairs({ "GameTooltip", "ItemRefTooltip" }) do
        local tooltip = rawget(_G, name)
        if type(tooltip) == "table" and tooltip.RefreshData and rawequal(Data.Call(tooltip.IsShown, tooltip), true) then
            local _, link = Data.Call(tooltip.GetItem, tooltip)
            if engine.IsSecret(link) or link ~= nil then pcall(tooltip.RefreshData, tooltip) end
        end
    end
end

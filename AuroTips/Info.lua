-- AuroTips' content (EverTips' design): class and reaction borders,
-- class-colored player names, the target line, Targeted by, item quality
-- borders and ID lines. Native lines are never rewritten or removed: their
-- text can be restricted, so AuroTips only adds its own lines and recolors
-- the name line. A hidden name keeps Blizzard's text with only the color
-- applied. Every value goes through the engine's restricted-value helpers;
-- anything unreadable is left out, never guessed.
local _, tips = ...
local engine = AuroEngine
local unpack = unpack or table.unpack
local IsSecret, SafeNumber, SafeString = engine.IsSecret, engine.SafeNumber, engine.SafeString

local function forbidden(frame)
    return type(frame) ~= "table" or not frame.IsForbidden or frame:IsForbidden()
end

-- Content goes only on tooltips AuroTips styles.
local function active(tt)
    return tips.active and tips.db and not forbidden(tt) and tips:IsSkinned(tt)
end
tips.ContentActive = function(_, tt) return active(tt) end

local function hex(r, g, b)
    return string.format("|cff%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5),
        math.floor(b * 255 + 0.5))
end
tips.Hex = function(_, r, g, b) return hex(r, g, b) end

-- A label in the suite's muted text color.
function tips:Muted(text)
    local c = engine.Skin.colors.muted
    return hex(c[1], c[2], c[3]) .. text .. "|r"
end

local function readable(value, kind)
    return not IsSecret(value) and type(value) == kind
end

-- The tooltip's left font string on line i.
local function lineText(tt, i)
    local name = tt.GetName and tt:GetName()
    return name and _G[name .. "TextLeft" .. i] or nil
end

-- Adds one line per population and returns its font string (or true). The
-- legacy OnTooltipSet* scripts can fire twice for the same content.
function tips:AddOnce(tt, key, text, r, g, b)
    local s = self.tooltipState[tt]
    if not s then return false end
    s.added = s.added or {}
    if s.added[key] then return false end
    tt:AddLine(text, r, g, b)
    local line = tt.NumLines and lineText(tt, tt:NumLines())
    s.added[key] = line or true
    return s.added[key]
end

-- The line added under key in this population, if any.
function tips:AddedLine(tt, key)
    local s = self.tooltipState[tt]
    local line = s and s.added and s.added[key]
    if type(line) == "table" then return line end
end

-- Blizzard sizes the tooltip on Show; added lines need one more.
function tips:Relayout(tt)
    if tt:IsShown() then tt:Show() end
end

-- The unit a tooltip shows; nil when there is none. Second value: restricted.
function tips:GetTooltipUnit(tt)
    tt = tt or GameTooltip
    if forbidden(tt) or type(tt.GetUnit) ~= "function" then return nil, false end
    local ok, _, unit = pcall(tt.GetUnit, tt)
    if not ok or IsSecret(unit) then return nil, true end
    if type(unit) ~= "string" then return nil, false end
    return unit, false
end

-- Class color for players, else reaction; nil when unreadable. Fourth value:
-- it is a class color.
function tips:UnitColor(unit)
    if not unit then return end
    local okPlayer, isPlayer = pcall(UnitIsPlayer, unit)
    if okPlayer and readable(isPlayer, "boolean") and isPlayer then
        local ok, _, class = pcall(UnitClass, unit)
        class = ok and SafeString(class)
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b, true end
    end
    if type(UnitIsTapDenied) == "function" then
        local ok, denied = pcall(UnitIsTapDenied, unit)
        if ok and readable(denied, "boolean") and denied then return 0.5, 0.5, 0.5, false end
    end
    local ok, reaction = pcall(UnitReaction, unit, "player")
    if ok and readable(reaction, "number") then
        local c = FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction]
        if c then return c.r, c.g, c.b, false end
    end
end

-- Names ----------------------------------------------------------------------------------------

local function restoreName(tt)
    local s = tips.tooltipState[tt]
    local saved = s and s.nameColor
    if not saved then return end
    s.nameColor = nil
    if saved.line.SetTextColor then saved.line:SetTextColor(unpack(saved.color)) end
end
tips.RestoreNameColor = function(_, tt) restoreName(tt) end

local function colorName(tt, r, g, b)
    local line = lineText(tt, 1)
    if not (line and line.SetTextColor) then return end
    local s = tips.tooltipState[tt]
    if not s.nameColor then
        local color = { 1, 1, 1, 1 }
        if line.GetTextColor then
            local ok, cr, cg, cb, ca = pcall(line.GetTextColor, line)
            if ok and SafeNumber(cr) and SafeNumber(cg) and SafeNumber(cb) then color = { cr, cg, cb, SafeNumber(ca, 1) } end
        end
        s.nameColor = { line = line, color = color }
    end
    line:SetTextColor(r, g, b)
end

-- Target and Targeted by -----------------------------------------------------------------------

local function same(a, b)
    local ok, value = pcall(UnitIsUnit, a, b)
    if not ok or IsSecret(value) then return nil end
    return value == true
end

local function coloredName(unit)
    local ok, name = pcall(UnitName, unit)
    name = ok and SafeString(name)
    if not name then return end
    local r, g, b = tips:UnitColor(unit)
    return r and (hex(r, g, b) .. name .. "|r") or name
end

local function targetText(unit)
    local target = unit .. "target"
    local ok, exists = pcall(UnitExists, target)
    if not ok or not readable(exists, "boolean") or not exists then return end
    if same(target, "player") then return "|cffff4040" .. string.upper(_G.YOU or "You") .. "|r" end
    return coloredName(target)
end

local function addTarget(tt, unit)
    if not tips.db.showTarget then return false end
    local text = targetText(unit)
    if not text then return false end
    return tips:AddOnce(tt, "target", tips:Muted((_G.TARGET or "Target") .. ":") .. " " .. text) and true or false
end

-- The group, player included; empty when solo.
local function members()
    local list = {}
    local okRaid, raid = pcall(IsInRaid)
    if okRaid and raid == true then
        local count = SafeNumber(GetNumGroupMembers and GetNumGroupMembers(), 0)
        for i = 1, count do list[#list + 1] = "raid" .. i end
        return list
    end
    local okGroup, group = pcall(IsInGroup)
    if not (okGroup and group == true) then return list end
    list[1] = "player"
    local count = SafeNumber(GetNumSubgroupMembers and GetNumSubgroupMembers(), 0)
    for i = 1, count do list[#list + 1] = "party" .. i end
    return list
end

-- Who in the group targets unit, in class colors. Out of combat only: the
-- comparison can be restricted in combat, and one unreadable member leaves
-- the whole line out rather than show part of it. Returns nil (no line),
-- or the names and their count.
function tips:TargetedBy(unit)
    if not (self.db.targetedBy and unit) or InCombatLockdown() then return end
    local group = members()
    if #group == 0 then return end
    local names = {}
    for _, member in ipairs(group) do
        local ok, exists = pcall(UnitExists, member .. "target")
        if ok and readable(exists, "boolean") and exists then
            local targets = same(member .. "target", unit)
            if targets == nil then return end
            if targets then
                local name = coloredName(member)
                if not name then return end
                names[#names + 1] = name
            end
        end
    end
    return names, #names
end

local function targetedByText(names, count)
    if count == 0 then return tips:Muted((_G.TARGETED_BY or "Targeted by") .. ": " .. (_G.NONE or "None")) end
    return tips:Muted((_G.TARGETED_BY or "Targeted by") .. " (" .. count .. "):") .. " " .. table.concat(names, ", ")
end

local function addTargetedBy(tt, unit)
    local names, count = tips:TargetedBy(unit)
    if not names or count == 0 then return false end
    return tips:AddOnce(tt, "targetedBy", targetedByText(names, count)) and true or false
end

-- A group member changed target while GameTooltip shows a unit: the line
-- follows. Out of combat only, as the line itself.
function tips:OnUnitTarget()
    local tt = GameTooltip
    if not (active(tt) and self.db.targetedBy and tt:IsShown()) or InCombatLockdown() then return end
    local unit = self:GetTooltipUnit(tt)
    if not unit then return end
    local names, count = self:TargetedBy(unit)
    if not names then return end
    local line = self:AddedLine(tt, "targetedBy")
    if line then
        line:SetText(targetedByText(names, count))
        self:Relayout(tt)
    elseif count > 0 and self:AddOnce(tt, "targetedBy", targetedByText(names, count)) then
        self:Relayout(tt)
    end
end

-- ID lines -------------------------------------------------------------------------------------

local function addID(tt, label, id)
    id = SafeNumber(id)
    if not (id and tips.db.showIDs) then return false end
    local c = engine.Skin.colors.muted
    return tips:AddOnce(tt, "id", label .. ": " .. id, c[1], c[2], c[3]) and true or false
end

-- The creature ID in an NPC's GUID; nil for players and objects.
function tips.NPCID(guid)
    guid = SafeString(guid)
    if not guid then return end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end

-- Units ----------------------------------------------------------------------------------------

function tips:OnUnitTooltip(tt, data)
    if not active(tt) then return end
    restoreName(tt)
    local unit = self:GetTooltipUnit(tt)
    -- A tooltip already showing gets no new OnShow when the unit changes.
    if self.ShouldHideInCombat and self:ShouldHideInCombat(tt, unit) then
        tt:Hide()
        return
    end
    local db, changed = self.db, false
    if unit then
        local r, g, b, isClass = self:UnitColor(unit)
        if r and db.unitBorder then self:SetBorderColor(tt, r, g, b) end
        if r and isClass and db.classNames then colorName(tt, r, g, b) end
        if addTarget(tt, unit) then changed = true end
        if addTargetedBy(tt, unit) then changed = true end
        if self.AddGuildRank and self:AddGuildRank(tt, unit) then changed = true end
        if self.AddItemLevel and self:AddItemLevel(tt, unit) then changed = true end
    end
    local guid = data and data.guid
    if not SafeString(guid) and unit and UnitGUID then
        local ok, value = pcall(UnitGUID, unit)
        guid = ok and value or nil
    end
    if addID(tt, "NPC ID", tips.NPCID(guid)) then changed = true end
    if self.UpdateHealth and tt == GameTooltip then self:UpdateHealth() end
    if changed then self:Relayout(tt) end
end

-- Items ----------------------------------------------------------------------------------------

local function quality(item)
    if C_Item and C_Item.GetItemQualityByID then
        local ok, value = pcall(C_Item.GetItemQualityByID, item)
        if ok and SafeNumber(value) then return value end
    end
    if GetItemInfo then
        local ok, _, _, value = pcall(GetItemInfo, item)
        if ok then return SafeNumber(value) end
    end
end

local function qualityColor(value)
    if C_Item and C_Item.GetItemQualityColor then
        local ok, r, g, b = pcall(C_Item.GetItemQualityColor, value)
        if ok and SafeNumber(r) and SafeNumber(g) and SafeNumber(b) then return r, g, b end
    end
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[value]
    if c then return c.r, c.g, c.b end
end

function tips:OnItemTooltip(tt, data)
    if not active(tt) then return end
    local link, id
    if type(tt.GetItem) == "function" then
        local ok, _, itemLink, itemID = pcall(tt.GetItem, tt)
        if ok then link, id = SafeString(itemLink), SafeNumber(itemID) end
    end
    id = SafeNumber(data and data.id) or id
    link = link or SafeString(data and data.hyperlink)
    local item = link or id
    if self.db.itemBorder and item then
        local value = quality(item)
        -- Common items keep the neutral border, so the other colors stand out.
        if value and value ~= 1 then
            local r, g, b = qualityColor(value)
            if r then self:SetBorderColor(tt, r, g, b) end
        end
    end
    local changed = self.AddItemLevelToItem and self:AddItemLevelToItem(tt, item) or false
    if addID(tt, "Item ID", id) then changed = true end
    if changed then self:Relayout(tt) end
end

-- Spells and auras -----------------------------------------------------------------------------

function tips:OnSpellTooltip(tt, data)
    if not active(tt) then return end
    local id = SafeNumber(data and data.id)
    if not id and type(tt.GetSpell) == "function" then
        local ok, _, spellID = pcall(tt.GetSpell, tt)
        if ok then id = SafeNumber(spellID) end
    end
    if addID(tt, "Spell ID", id) then self:Relayout(tt) end
end

-- Hooks ----------------------------------------------------------------------------------------

-- A cleared tooltip loses its name color; the line refs went with s.added.
function tips:OnCleared(tt)
    restoreName(tt)
    if tt == GameTooltip and self.ClearHealthText then self:ClearHealthText() end
end

function tips:RestoreAllNameColors()
    for tt in pairs(self.tooltipState) do restoreName(tt) end
end

local function call(method)
    return function(tt, data)
        if not tips.active then return end
        -- A restricted data table errors when indexed: treat it as missing.
        if not engine.CanAccessTable(data) then data = nil end
        local ok, failure = pcall(tips[method], tips, tt, data)
        if not ok then geterrorhandler()(failure) end
    end
end

-- Mainline-style clients build tooltips from tooltip data, with post-calls
-- per data type; older ones fire the OnTooltipSet* scripts. Installed once;
-- inert while off.
local hooked = false
function tips:InstallInfoHooks()
    if hooked then return end
    hooked = true
    local processor = _G.TooltipDataProcessor
    local types = _G.Enum and _G.Enum.TooltipDataType
    if processor and type(processor.AddTooltipPostCall) == "function" and types then
        local handlers = { Unit = "OnUnitTooltip", Item = "OnItemTooltip", Spell = "OnSpellTooltip",
            UnitAura = "OnSpellTooltip" }
        for kind, method in pairs(handlers) do
            if types[kind] ~= nil then processor.AddTooltipPostCall(types[kind], call(method)) end
        end
        self.contentHooks = "data"
        return
    end
    local scripts = { OnTooltipSetUnit = "OnUnitTooltip", OnTooltipSetItem = "OnItemTooltip",
        OnTooltipSetSpell = "OnSpellTooltip" }
    for _, name in ipairs({ "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
        "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2" }) do
        local tt = _G[name]
        if not forbidden(tt) and type(tt.HasScript) == "function" then
            for script, method in pairs(scripts) do
                if tt:HasScript(script) == true then tt:HookScript(script, call(method)) end
            end
        end
    end
    self.contentHooks = "scripts"
end

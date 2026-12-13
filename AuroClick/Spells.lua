-- The spellbook: learned, castable spells for the editor's search, the
-- presets and the "not learned" warnings. Ported from EverClick's
-- SpellPicker.lua; every client value is checked, and a restricted or missing
-- one stops the read with a message instead of a wrong list.
local addonName, click = ...
local engine = AuroEngine

local function number(value)
    assert(not engine.IsSecret(value) and type(value) == "number" and value >= 0 and value < math.huge
        and value == math.floor(value), "The spellbook is unavailable or restricted.")
    return value
end

local function readFlyout(id, add)
    id = number(id)
    assert(type(GetFlyoutInfo) == "function" and type(GetFlyoutSlotInfo) == "function",
        "Flyout spells cannot be listed on this client.")
    local _, _, count, known = GetFlyoutInfo(id)
    assert(not engine.IsSecret(known), "Flyout spells are restricted.")
    if not known then return end
    count = number(count)
    assert(count <= 200, "A flyout reported too many spells.")
    for slot = 1, count do
        local spellID, overrideID, learned, name = GetFlyoutSlotInfo(id, slot)
        assert(not engine.IsSecret(learned) and not engine.IsSecret(overrideID), "A flyout spell is restricted.")
        if learned then
            spellID = number(overrideID and overrideID ~= 0 and overrideID or spellID)
            local icon
            if C_Spell and C_Spell.GetSpellInfo then
                local info = C_Spell.GetSpellInfo(spellID)
                if type(info) == "table" and engine.CanAccessTable(info) then name, icon = info.name, info.iconID end
            end
            add(spellID, name, icon)
        end
    end
end

-- { { id, name, icon, rank } } sorted by name. Errors with a message when unreadable.
function click:ReadKnownSpells()
    local spells, seen = {}, {}
    local modern = C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo
        and C_SpellBook.GetSpellBookItemInfo
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    local book = BOOKTYPE_SPELL or "spell"
    local function add(id, name, icon, rank)
        id = number(id)
        assert(id > 0, "The spellbook returned an invalid spell ID.")
        name = engine.SafeString(name)
        assert(name and name ~= "", "Spell names are still loading. Try again in a moment.")
        if seen[id] then return end
        seen[id] = true
        if engine.IsSecret(icon) then icon = nil end
        spells[#spells + 1] = { id = id, name = name, icon = icon, rank = engine.SafeString(rank, "") }
    end
    assert(modern or (type(GetNumSpellTabs) == "function" and type(GetSpellTabInfo) == "function"
        and type(GetSpellBookItemInfo) == "function" and type(GetSpellBookItemName) == "function"),
        "The spellbook cannot be read on this client. Type a spell name instead.")
    local tabs = number(modern and C_SpellBook.GetNumSpellBookSkillLines() or GetNumSpellTabs())
    assert(tabs <= 100, "The spellbook returned too many tabs.")
    local spellType = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell or 1
    local flyoutType = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Flyout or 4
    for tab = 1, tabs do
        local offset, count, hidden
        if modern then
            local line = C_SpellBook.GetSpellBookSkillLineInfo(tab)
            assert(type(line) == "table" and engine.CanAccessTable(line), "A spellbook tab is restricted.")
            assert(not engine.IsSecret(line.offSpecID) and not engine.IsSecret(line.shouldHide),
                "A spellbook tab is restricted.")
            offset, count = line.itemIndexOffset, line.numSpellBookItems
            hidden = (line.offSpecID ~= nil and line.offSpecID ~= 0) or line.shouldHide
        else
            local _, _, start, total, _, offSpec = GetSpellTabInfo(tab)
            assert(not engine.IsSecret(offSpec), "A spellbook tab is restricted.")
            offset, count, hidden = start, total, offSpec and offSpec ~= 0
        end
        offset, count = number(offset), number(count)
        assert(offset + count <= 10000 and count <= 2000, "A spellbook tab has an invalid range.")
        if not hidden then
            for slot = offset + 1, offset + count do
                if modern then
                    local info = C_SpellBook.GetSpellBookItemInfo(slot, bank)
                    assert(info == nil or (type(info) == "table" and engine.CanAccessTable(info)),
                        "A spellbook entry is restricted.")
                    if info then
                        assert(not engine.IsSecret(info.isPassive) and not engine.IsSecret(info.isOffSpec)
                            and not engine.IsSecret(info.itemType) and not engine.IsSecret(info.spellID),
                            "A spellbook entry is restricted.")
                        if info.itemType == spellType and info.spellID and not info.isPassive and not info.isOffSpec then
                            add(info.spellID, info.name, info.iconID, info.subName)
                        elseif info.itemType == flyoutType and not info.isOffSpec then
                            readFlyout(info.actionID, add)
                        end
                    end
                else
                    local kind, id = GetSpellBookItemInfo(slot, book)
                    assert(not engine.IsSecret(kind), "A spellbook entry is restricted.")
                    if kind == "SPELL" then
                        local passive = type(IsPassiveSpell) == "function" and IsPassiveSpell(slot, book)
                        assert(not engine.IsSecret(passive), "A spellbook entry is restricted.")
                        if not passive then
                            local name, rank = GetSpellBookItemName(slot, book)
                            local icon = type(GetSpellBookItemTexture) == "function" and GetSpellBookItemTexture(slot, book)
                            add(id, name, icon or nil, rank)
                        end
                    elseif kind == "FLYOUT" then
                        readFlyout(id, add)
                    end
                end
            end
        end
    end
    table.sort(spells, function(a, b)
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
    end)
    return spells
end

local function baseName(name)
    return (name:gsub("%s*%b()%s*$", ""):lower())
end
click.BaseSpellName = baseName

-- Learned spells by ID and rank-less lowercase name; nil while unreadable.
-- Kept until the spellbook changes (tooltips ask often).
local cached
function click:KnownSpellIndex()
    if cached ~= nil then return cached or nil end
    local ok, spells = pcall(self.ReadKnownSpells, self)
    if not ok or type(spells) ~= "table" or #spells == 0 then
        cached = false
        return nil
    end
    local index = { ids = {}, names = {}, spells = spells }
    for _, spell in ipairs(spells) do
        index.ids[spell.id] = true
        index.names[baseName(spell.name)] = true
    end
    cached = index
    return index
end

function click:ForgetSpells() cached = nil end

-- True unless the spellbook can be read and the spell is surely not in it.
function click:SpellKnown(spell, index)
    index = index or self:KnownSpellIndex()
    if not index then return true end
    if type(spell) == "number" then
        if index.ids[spell] then return true end
        local name = self:SpellName(spell)
        return name ~= nil and index.names[baseName(name)] == true
    end
    if type(spell) ~= "string" then return true end
    return index.names[baseName(spell)] == true
end

-- Learned spells whose name contains the text (case ignored), at most limit.
function click:SearchSpells(text, limit)
    local index = self:KnownSpellIndex()
    if not index then
        local ok, failure = pcall(self.ReadKnownSpells, self)
        return {}, ok and "No spells found in the spellbook yet." or (tostring(failure):gsub("^.-:%d+: ", ""))
    end
    local query = type(text) == "string" and text:lower() or ""
    -- One row per spell: a binding by name casts the highest rank.
    local found, seen = {}, {}
    for _, spell in ipairs(index.spells) do
        local name = spell.name:lower()
        if not seen[name] and (query == "" or name:find(query, 1, true)) then
            seen[name] = true
            found[#found + 1] = spell
            if limit and #found >= limit then break end
        end
    end
    return found
end

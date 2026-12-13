-- Class starter bindings for Forever's nine classes (EverClick's Presets.lua,
-- without the modern classes and their era logic). One entry per click: the
-- first learned spell in the list wins, matched by name, so any rank counts
-- and the binding casts the highest rank. A spell fills one click per set.
--   Healers: Shift-left quick heal, Ctrl-left big heal, Shift-right heal over
--   time, Ctrl-right cleanse, Ctrl-middle the second cleanse, Middle a
--   shield or cooldown, Alt-left a class heal, Alt-right resurrection.
--   Out of combat, Shift-middle and Alt-middle cast group buffs (Shift-Alt-
--   middle Kings for paladins), so a misclick never costs a global cooldown
--   in a fight. Ctrl-right on enemies removes their buffs where a class can.
--   Other classes get their friendly utility.
-- Spells the client lacks are skipped (checked against the spellbook).
local addonName, click = ...
local engine = AuroEngine

local PRESETS = {
    PRIEST = {
        { "shift-left", 2061, 2050 },           -- Flash Heal, Lesser Heal
        { "ctrl-left", 2060, 2054, 2050 },      -- Greater Heal, Heal, Lesser Heal
        { "shift-right", 139 },                 -- Renew
        { "ctrl-right", 527 },                  -- Dispel Magic
        { "ctrl-middle", 552, 528 },            -- Abolish Disease, Cure Disease
        { "ctrl-right", 527, set = "hostile" }, -- Dispel Magic
        { "middle", 17 },                       -- Power Word: Shield
        { "alt-left", 10060 },                  -- Power Infusion
        { "alt-right", 2006, set = "ooc" },     -- Resurrection
        { "shift-middle", 21562, 1243, set = "ooc" }, -- Prayer of / Power Word: Fortitude
        { "alt-middle", 14752, 976, set = "ooc" },    -- Divine Spirit, Shadow Protection
    },
    DRUID = {
        { "shift-left", 8936 },                 -- Regrowth
        { "ctrl-left", 5185, 8936 },            -- Healing Touch, Regrowth
        { "shift-right", 774 },                 -- Rejuvenation
        { "ctrl-right", 2782, 2893, 8946 },     -- Remove Curse, Abolish Poison, Cure Poison
        { "ctrl-middle", 2893, 8946 },          -- Abolish Poison, Cure Poison
        { "middle", 18562 },                    -- Swiftmend
        { "alt-left", 29166 },                  -- Innervate
        -- Rebirth is the druid's resurrection, in and out of combat.
        { "alt-right", 20484, set = "ooc" },
        { "alt-right", 20484, set = "combat" },
        { "shift-middle", 21849, 1126, set = "ooc" }, -- Gift / Mark of the Wild
        { "alt-middle", 467, set = "ooc" },     -- Thorns
    },
    PALADIN = {
        { "shift-left", 19750, 635 },           -- Flash of Light, Holy Light
        { "ctrl-left", 635 },                   -- Holy Light
        { "shift-right", 20473, 1044 },         -- Holy Shock, Blessing of Freedom
        { "ctrl-right", 4987, 1152 },           -- Cleanse, Purify
        { "middle", 1022 },                     -- Blessing of Protection
        { "alt-left", 633 },                    -- Lay on Hands
        { "alt-right", 7328, set = "ooc" },     -- Redemption
        { "shift-middle", 19740, set = "ooc" }, -- Blessing of Might
        { "alt-middle", 19742, set = "ooc" },   -- Blessing of Wisdom
        { "shift-alt-middle", 20217, set = "ooc" }, -- Blessing of Kings
    },
    SHAMAN = {
        { "shift-left", 8004, 331 },            -- Lesser Healing Wave, Healing Wave
        { "ctrl-left", 331 },                   -- Healing Wave
        { "shift-right", 1064 },                -- Chain Heal
        { "ctrl-right", 526, 2870 },            -- Cure Poison, Cure Disease
        { "ctrl-middle", 2870 },                -- Cure Disease
        { "alt-right", 2008, set = "ooc" },     -- Ancestral Spirit
        { "ctrl-right", 370, set = "hostile" }, -- Purge
    },
    MAGE = {
        { "ctrl-right", 475 },                  -- Remove Lesser Curse
        { "shift-right", 1459 },                -- Arcane Intellect
        { "shift-middle", 23028, 1008, set = "ooc" }, -- Arcane Brilliance, Amplify Magic
        { "alt-middle", 604, set = "ooc" },     -- Dampen Magic
    },
    WARLOCK = {
        { "shift-right", 5697 },                -- Unending Breath
        { "ctrl-right", 132, set = "ooc" },     -- Detect Invisibility
    },
    HUNTER = {
        { "ctrl-right", 19801, set = "hostile" }, -- Tranquilizing Shot
    },
    ROGUE = {},
    WARRIOR = {},
}
click.PRESETS = PRESETS

local REACTION_OR_ANY = { "general", "friendly", "hostile", "combat", "ooc" }

-- The preset's slots that have a learned spell: { combo, set, name }.
local function resolve(preset, spells)
    local byID, byName, resolved, used = {}, {}, {}, {}
    for _, spell in ipairs(spells) do
        byID[spell.id] = spell.name
        byName[click.BaseSpellName(spell.name)] = spell.name
    end
    for _, slot in ipairs(preset) do
        local set = slot.set or "friendly"
        for i = 2, #slot do
            local name = byID[slot[i]] or click:SpellName(slot[i])
            local known = name and byName[click.BaseSpellName(name)]
            if known and not used[set .. ":" .. known] then
                used[set .. ":" .. known] = true
                resolved[#resolved + 1] = { combo = slot[1], set = set, name = known }
                break
            end
        end
    end
    return resolved
end

local function occupied(combo, set)
    for _, other in ipairs(REACTION_OR_ANY) do
        local same = other == set or other == "general"
            or (set == "friendly" and (other == "combat" or other == "ooc"))
            or ((set == "combat" or set == "ooc") and other == "friendly")
        if same and click:Set(other)[combo] ~= nil then return true end
    end
    return false
end

local function anyBinding(profile)
    for _, bindings in pairs(profile.sets) do
        if next(bindings) then return true end
    end
    return false
end

-- Fills the active set with the class preset. Automatic (manual false): a new
-- empty set gets the preset once; a set that started from it gets newly
-- learned spells in slots never used, so a binding you cleared stays cleared.
-- Hand-built sets are left alone. manual: Add missing class spells, every
-- free slot. Returns ok, message, added.
function click:ApplyPreset(manual)
    if not self.db then return false, "AuroClick is not ready yet.", 0 end
    if self.db.perSpec and not self.specKey then
        return false, "Waiting for the talent group; the class bindings are unchanged.", 0
    end
    local className, class = UnitClass("player")
    local preset = not engine.IsSecret(class) and PRESETS[class]
    if not preset or #preset == 0 then return false, "There are no starter bindings for this class.", 0 end
    local profile = self:Profile()
    local state = profile.preset
    local levelUp = not manual and state.initialized
    if levelUp and not state.applied then return true, nil, 0 end
    if not manual and not levelUp and anyBinding(profile) then
        state.initialized = true
        return true, nil, 0
    end
    local ok, spells = pcall(self.ReadKnownSpells, self)
    local resolved
    if ok then ok, resolved = pcall(resolve, preset, spells) end
    if not ok then
        if levelUp or not manual then return false, nil, 0 end
        return false, "The spellbook could not be read: " .. (tostring(resolved or spells):gsub("^.-:%d+: ", ""))
            .. " Try Add missing class spells again once it loads.", 0
    end
    if #resolved == 0 then
        if not manual then return true, nil, 0 end
        return false, "None of the class starter spells are learned yet.", 0
    end
    local added, lines = 0, {}
    for _, entry in ipairs(resolved) do
        local key = entry.set .. ":" .. entry.combo
        if occupied(entry.combo, entry.set) then
            state.seen[key] = true
        elseif not (levelUp and state.seen[key])
            and ((entry.set ~= "combat" and entry.set ~= "ooc") or self:ConditionsSupported()) then
            self:Set(entry.set)[entry.combo] = { type = "spell", spell = entry.name }
            state.seen[key] = true
            added = added + 1
            lines[#lines + 1] = self:ComboLabel(entry.combo) .. " " .. entry.name
                .. " (" .. self.SET_LABELS[entry.set] .. ")"
        end
    end
    state.initialized = true
    if added > 0 then
        state.applied = true
        self:Apply()
        self:Changed()
    end
    local message = added > 0 and ("Added " .. added .. " " .. engine.SafeString(className, "class")
        .. " binding(s): " .. table.concat(lines, "; ") .. "." .. (InCombatLockdown() and " They apply after combat." or ""))
        or "No free starter slots; your bindings are unchanged."
    if not manual and added > 0 then print("AuroClick: " .. message) end
    return true, message, added
end

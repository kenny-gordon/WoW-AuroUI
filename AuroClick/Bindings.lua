-- AuroClick's bindings: combos, actions and the sets they live in. Ported from
-- EverClick's ClickCast.lua (combo parsing, validation, entries) without the
-- attribute writing, which is Apply.lua's.
--
-- A combo is "[shift-][ctrl-][alt-]<button>": left, right, middle, button4,
-- button5, wheelup, wheeldown or key-<key>. Sets:
--   general   All units, the fallback (plain left Target, right Unit menu);
--   friendly  friendly units, through Blizzard's secure help remap;
--   hostile   hostile units, through the harm remap;
--   combat    in combat only;  ooc  out of combat only;
--   global    keys and the wheel on whatever unit is under the mouse, the
--             world included (Clique's global set, new in AuroClick).
-- Priority on a unit frame: reaction, then combat state, then All units.
local addonName, click = ...
local engine = AuroEngine

click.SETS = { "general", "friendly", "hostile", "combat", "ooc", "global" }
click.SET_LABELS = {
    general = "All units", friendly = "Friendly units", hostile = "Hostile units",
    combat = "In combat", ooc = "Out of combat", global = "Anywhere (mouseover)",
}
local IS_SET = {}
for _, set in ipairs(click.SETS) do IS_SET[set] = true end

local BUTTON_NUM = { left = 1, right = 2, middle = 3, button4 = 4, button5 = 5 }
local MOD_ORDER = { "shift", "ctrl", "alt" }
local KEYS = { space = true, tab = true, enter = true, backspace = true,
    insert = true, delete = true, home = true, ["end"] = true, pageup = true, pagedown = true,
    up = true, down = true, left = true, right = true, minus = true, equals = true,
    comma = true, period = true, slash = true, semicolon = true, apostrophe = true,
    leftbracket = true, rightbracket = true, backslash = true, grave = true,
    numpadplus = true, numpadminus = true, numpadmultiply = true, numpaddivide = true,
    numpaddecimal = true, numpadenter = true }
local KEY_CODES = { minus = "-", equals = "=", comma = ",", period = ".", slash = "/",
    semicolon = ";", apostrophe = "'", leftbracket = "[", rightbracket = "]",
    backslash = "\\", grave = "`" }
-- Blizzard's binding names for the keys whose name is not the key itself.
local BINDING_NAMES = { space = "SPACE", tab = "TAB", enter = "ENTER", backspace = "BACKSPACE",
    insert = "INSERT", delete = "DELETE", home = "HOME", ["end"] = "END", pageup = "PAGEUP",
    pagedown = "PAGEDOWN", up = "UP", down = "DOWN", left = "LEFT", right = "RIGHT",
    numpadplus = "NUMPADPLUS", numpadminus = "NUMPADMINUS", numpadmultiply = "NUMPADMULTIPLY",
    numpaddivide = "NUMPADDIVIDE", numpaddecimal = "NUMPADDECIMAL", numpadenter = "ENTER" }
for i = 0, 9 do KEYS[tostring(i)], KEYS["numpad" .. i] = true, true end
for i = 0, 9 do BINDING_NAMES["numpad" .. i] = "NUMPAD" .. i end
for i = 1, 24 do KEYS["f" .. i] = true end
for i = string.byte("a"), string.byte("z") do KEYS[string.char(i)] = true end

-- Blizzard's secure code reads modifiers in alt-ctrl-shift order.
local SECURE_PREFIX = {
    ["shift-ctrl-"] = "ctrl-shift-", ["shift-alt-"] = "alt-shift-",
    ["ctrl-alt-"] = "alt-ctrl-", ["shift-ctrl-alt-"] = "alt-ctrl-shift-",
}
click.SECURE_PREFIX = SECURE_PREFIX
local PREFIX_RANK = {}
for i, prefix in ipairs({ "", "shift-", "ctrl-", "alt-", "shift-ctrl-", "shift-alt-", "ctrl-alt-", "shift-ctrl-alt-" }) do
    PREFIX_RANK[prefix] = i
end

click.ACTION_TYPES = {
    { value = "spell", label = "Spell" },
    { value = "item", label = "Item" },
    { value = "macro", label = "Macro (by name)" },
    { value = "macrotext", label = "Macro text" },
    { value = "target", label = "Target unit" },
    { value = "togglemenu", label = "Unit menu" },
    { value = "focus", label = "Set focus" },
    { value = "assist", label = "Assist unit" },
    { value = "none", label = "Do nothing" },
}
local ACTION_LABEL = {}
for _, choice in ipairs(click.ACTION_TYPES) do ACTION_LABEL[choice.value] = choice.label end
local NEEDS_VALUE = { spell = true, item = true, macro = true, macrotext = true }
click.NEEDS_VALUE = NEEDS_VALUE

-- Plain left Target and right Unit menu, unless a binding replaces them.
click.DEFAULTS = { left = { type = "target" }, right = { type = "togglemenu" } }

-- "shift-left" -> "shift-", 1, "left", "shift-left"; a key or the wheel gives a
-- string suffix ("-acf", "-acwheelup") for the hover proxy's click.
function click:ParseCombo(combo)
    if type(combo) ~= "string" or engine.IsSecret(combo) then return nil end
    combo = combo:lower()
    if combo:match("^%-") or combo:match("%-$") or combo:find("%-%-") then return nil end
    local mods = {}
    while true do
        local modifier, rest = combo:match("^(%a+)%-(.+)$")
        if modifier ~= "shift" and modifier ~= "ctrl" and modifier ~= "alt" then break end
        if mods[modifier] then return nil end
        mods[modifier] = true
        combo = rest
    end
    local name, num = combo, BUTTON_NUM[combo]
    if combo == "wheelup" or combo == "wheeldown" then
        num = "-ac" .. combo
    elseif combo:sub(1, 4) == "key-" and KEYS[combo:sub(5)] then
        num = "-ac" .. combo:sub(5)
    end
    if not num then return nil end
    local parts = {}
    for _, mod in ipairs(MOD_ORDER) do if mods[mod] then parts[#parts + 1] = mod end end
    local prefix = #parts > 0 and (table.concat(parts, "-") .. "-") or ""
    return prefix, num, name, prefix .. name
end

function click:IsKeyCombo(combo)
    local _, num = self:ParseCombo(combo)
    return type(num) == "string"
end

-- The override binding for a key or wheel combo ("CTRL-F", "SHIFT-MOUSEWHEELUP")
-- and the proxy click name ("acf").
function click:HoverKey(combo)
    local prefix, suffix, name = self:ParseCombo(combo)
    if not prefix or type(suffix) ~= "string" then return nil end
    local key
    if name == "wheelup" then key = "MOUSEWHEELUP"
    elseif name == "wheeldown" then key = "MOUSEWHEELDOWN"
    else
        local bare = name:sub(5)
        key = BINDING_NAMES[bare] or KEY_CODES[bare] or bare:upper()
    end
    return (SECURE_PREFIX[prefix] or prefix):upper() .. key, suffix:sub(2)
end

local function modifiers()
    return (IsShiftKeyDown() and "shift-" or "") .. (IsControlKeyDown() and "ctrl-" or "")
        .. (IsAltKeyDown() and "alt-" or "")
end

-- A combo from a key the editor captured ("F", "-", "NUMPAD1", "SPACE").
function click:ComboFromKey(key)
    if type(key) ~= "string" then return nil end
    key = key:lower()
    for name, code in pairs(KEY_CODES) do if key == code then key = name; break end end
    if not KEYS[key] then return nil end
    return modifiers() .. "key-" .. key
end

local MOUSE = { LeftButton = "left", RightButton = "right", MiddleButton = "middle",
    Button4 = "button4", Button5 = "button5" }
function click:ComboFromClick(mouseButton)
    local name = MOUSE[mouseButton]
    return name and (modifiers() .. name) or nil
end

function click:ComboFromWheel(delta)
    return modifiers() .. (delta > 0 and "wheelup" or "wheeldown")
end

-- Labels ----------------------------------------------------------------------------------------

local BUTTON_LABELS = { left = "Left", right = "Right", middle = "Middle", button4 = "Mouse 4",
    button5 = "Mouse 5", wheelup = "Wheel up", wheeldown = "Wheel down" }

-- "shift-ctrl-left" -> "Shift-Ctrl-Left", "alt-key-f" -> "Alt-F"
function click:ComboLabel(combo)
    local prefix, _, name = self:ParseCombo(combo)
    if not prefix then return tostring(combo) end
    local parts = {}
    for mod in prefix:gmatch("(%a+)%-") do parts[#parts + 1] = mod:sub(1, 1):upper() .. mod:sub(2) end
    parts[#parts + 1] = BUTTON_LABELS[name] or (name:sub(1, 4) == "key-" and name:sub(5):upper()) or name
    return table.concat(parts, "-")
end

function click:SpellName(spell)
    if type(spell) ~= "number" then return engine.SafeString(spell) end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spell)
        if ok and type(info) == "table" and engine.CanAccessTable(info) then return engine.SafeString(info.name) end
    elseif type(GetSpellInfo) == "function" then
        local ok, name = pcall(GetSpellInfo, spell)
        if ok then return engine.SafeString(name) end
    end
end

function click:ActionLabel(action)
    if action.type == "spell" then return self:SpellName(action.spell) or ("Spell " .. tostring(action.spell)) end
    if action.type == "item" then return tostring(action.item) end
    if action.type == "macro" then
        if action.macrotext then return "Macro: " .. action.macrotext end
        return "Macro: " .. tostring(action.macro)
    end
    return ACTION_LABEL[action.type] or action.type
end

-- Validation ------------------------------------------------------------------------------------

local function validValue(value)
    if type(value) == "number" then return value > 0 and value < math.huge and value == math.floor(value) end
    return type(value) == "string" and value:find("%S") ~= nil
end

function click:IsValidAction(action)
    if type(action) ~= "table" or not ACTION_LABEL[action.type] or action.type == "macrotext" then return false end
    if action.type == "spell" then return validValue(action.spell) end
    if action.type == "item" then return validValue(action.item) end
    if action.type == "macro" then
        return (validValue(action.macro) and type(action.macro) == "string" and action.macrotext == nil)
            or (action.macro == nil and type(action.macrotext) == "string" and validValue(action.macrotext))
    end
    return true
end

-- An action from a type and a typed value: ok, action or nil, message.
function click:MakeAction(kind, value)
    if type(kind) ~= "string" then return nil, "Choose an action." end
    kind = kind:lower()
    if not ACTION_LABEL[kind] then
        return nil, "Unknown action '" .. kind .. "'. Use spell, item, macro, macrotext, target, togglemenu, "
            .. "focus, assist or none."
    end
    if type(value) == "string" then value = value:match("^%s*(.-)%s*$") end
    if value == "" then value = nil end
    if not NEEDS_VALUE[kind] then return { type = kind } end
    if not validValue(value) then return nil, ACTION_LABEL[kind] .. " needs a name, an ID or macro text." end
    if kind == "macrotext" then return { type = "macro", macrotext = value } end
    if kind == "macro" then return { type = "macro", macro = value } end
    if tonumber(value) then
        local id = tonumber(value)
        if not validValue(id) then return nil, "Spell and item IDs are positive whole numbers." end
        value = id
    end
    return { type = kind, [kind] = value }
end

-- The sets ---------------------------------------------------------------------------------------

function click:IsSet(set) return IS_SET[set] == true end

function click:NewProfile()
    local profile = { sets = {}, preset = { initialized = false, applied = false, seen = {} } }
    for _, set in ipairs(self.SETS) do profile.sets[set] = {} end
    return profile
end

-- The player's class token ("DRUID"), the key of its bindings.
function click:ClassKey()
    local ok, _, class = pcall(UnitClass, "player")
    if ok and type(class) == "string" and not engine.IsSecret(class) and class ~= "" then return class end
    return "UNKNOWN"
end

-- This class's bindings in the profile, so characters of different classes
-- on one profile (Default) never share spells: { sets, preset, specs }.
function click:ClassProfile()
    local db = self.db
    db.classes = type(db.classes) == "table" and db.classes or {}
    local key = self:ClassKey()
    local profile = db.classes[key]
    if type(profile) ~= "table" then
        profile = self:NewProfile()
        db.classes[key] = profile
    end
    profile.specs = type(profile.specs) == "table" and profile.specs or {}
    return profile
end

-- The binding profile in use: the class's, or its talent group's.
function click:Profile()
    local base = self:ClassProfile()
    if self.db.perSpec and self.specKey then
        base.specs[self.specKey] = base.specs[self.specKey] or self:NewProfile()
        return base.specs[self.specKey]
    end
    return base
end

function click:Set(set)
    local profile = self:Profile()
    profile.sets[set] = profile.sets[set] or {}
    return profile.sets[set]
end

-- Sorted entries of a set: { combo, action, set, isDefault, rank }.
function click:Entries(set)
    local found, defaults = {}, {}
    if set == "general" then
        for combo, action in pairs(self.DEFAULTS) do found[combo], defaults[combo] = action, true end
    end
    for combo, action in pairs(self:Set(set)) do
        local _, _, _, normalized = self:ParseCombo(combo)
        if normalized and self:IsValidAction(action) then
            found[normalized], defaults[normalized] = action, nil
        end
    end
    local out = {}
    for combo, action in pairs(found) do
        local prefix, num = self:ParseCombo(combo)
        local rank = (type(num) == "number" and num or 10) * 100 + (PREFIX_RANK[prefix] or 99)
        out[#out + 1] = { combo = combo, action = action, set = set, isDefault = defaults[combo] or false, rank = rank }
    end
    table.sort(out, function(a, b)
        if a.rank == b.rank then return a.combo < b.combo end
        return a.rank < b.rank
    end)
    return out
end

-- Saves a binding. Returns ok, message.
function click:Bind(set, combo, action)
    if not self:IsSet(set) then return false, "Choose a set: general, friendly, hostile, combat, ooc or global." end
    local _, num, _, normalized = self:ParseCombo(combo)
    if not normalized then
        return false, "'" .. tostring(combo) .. "' is not a click. Use left, right, middle, button4, button5, "
            .. "wheelup, wheeldown or key-<key>, with shift-, ctrl- and alt- in front."
    end
    if set == "global" and type(num) == "number" then
        return false, "Anywhere bindings are keys and the wheel only; mouse clicks in the world stay the game's."
    end
    if not self:IsValidAction(action) then return false, "That action is not complete." end
    self:Set(set)[normalized] = action
    self:Apply()
    local message = "Bound " .. self:ComboLabel(normalized) .. " to " .. self:ActionLabel(action)
        .. " (" .. self.SET_LABELS[set] .. ")."
    if InCombatLockdown() then message = message .. " It applies after combat." end
    if action.type == "spell" and not self:SpellKnown(action.spell) then
        message = message .. " That spell is not in your spellbook yet."
    end
    if self:IgnoredByBlizzard(normalized, action, set) then
        message = message .. " Blizzard's unit buttons ignore Target and Unit menu on Shift, Ctrl and Alt clicks."
    end
    return true, message
end

function click:Unbind(set, combo)
    if not self:IsSet(set) then return false end
    local _, _, _, normalized = self:ParseCombo(combo)
    local bindings = self:Set(set)
    if not normalized or bindings[normalized] == nil then return false end
    bindings[normalized] = nil
    self:Apply()
    return true
end

-- Damaged saved bindings are dropped and logged (repair). Returns the count.
function click:Normalize(profile)
    local dropped = 0
    if type(profile.sets) ~= "table" then profile.sets, dropped = {}, 1 end
    for key in pairs(profile.sets) do
        if not IS_SET[key] then profile.sets[key], dropped = nil, dropped + 1 end
    end
    for _, set in ipairs(self.SETS) do
        local bindings = profile.sets[set]
        if type(bindings) ~= "table" then
            profile.sets[set], dropped = {}, dropped + (bindings == nil and 0 or 1)
        else
            local clean, names = {}, {}
            for combo in pairs(bindings) do if type(combo) == "string" then names[#names + 1] = combo end end
            table.sort(names)
            for _, combo in ipairs(names) do
                local _, num, _, normalized = self:ParseCombo(combo)
                local action = bindings[combo]
                if normalized and self:IsValidAction(action) and not (set == "global" and type(num) == "number") then
                    if not clean[normalized] or combo == normalized then clean[normalized] = action end
                else
                    dropped = dropped + 1
                end
            end
            for combo in pairs(bindings) do bindings[combo] = nil end
            for combo, action in pairs(clean) do bindings[combo] = action end
        end
    end
    if type(profile.preset) ~= "table" then profile.preset = { initialized = false, applied = false, seen = {} } end
    if type(profile.preset.seen) ~= "table" then profile.preset.seen = {} end
    return dropped
end

-- Target or Unit menu on a modified click in a set without a reaction: on
-- clients with Blizzard Click Casting, Blizzard's unit buttons ignore it.
function click:IgnoredByBlizzard(combo, action, set)
    if not C_ClickBindings or type(action) ~= "table" then return false end
    if action.type ~= "target" and action.type ~= "togglemenu" then return false end
    if set == "friendly" or set == "hostile" or set == "global" then return false end
    local prefix, num = self:ParseCombo(combo)
    return prefix ~= nil and prefix ~= "" and type(num) == "number"
end

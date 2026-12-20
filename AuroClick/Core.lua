-- AuroClick: settings, commands, talent groups, warnings and module
-- registration (/auro click). Bindings.lua holds the bindings, Apply.lua,
-- Hover.lua and Header.lua write them, Sources.lua finds the frames.
local addonName, click = ...
local engine = AuroEngine
_G.AuroClick = click
local db, handle

-- Bindings live per class (classes.DRUID = { sets, preset, specs }); the rest
-- is shared by the profile.
local defaults = { perSpec = false, tooltip = true, excluded = {}, editor = {}, classes = {} }
click.defaults = defaults

-- Something changed that the settings page or the editor shows.
function click:Changed()
    engine:RefreshOptions()
    if self.Editor then self.Editor:Refresh() end
end

-- Repair ----------------------------------------------------------------------------------------

local function repair(saved)
    local fixed = {}
    for _, key in ipairs({ "perSpec", "tooltip" }) do
        if type(saved[key]) ~= "boolean" then
            saved[key] = defaults[key]
            fixed[#fixed + 1] = key
        end
    end
    for _, key in ipairs({ "excluded", "editor", "classes" }) do
        if type(saved[key]) ~= "table" then
            saved[key] = {}
            fixed[#fixed + 1] = key
        end
    end
    for name, value in pairs(saved.excluded) do
        if type(name) ~= "string" or value ~= true then saved.excluded[name] = nil end
    end
    -- Bindings from before they were kept per class go to the classes whose
    -- starter spells they are; the rest stay with this character's class.
    if saved.sets ~= nil or saved.preset ~= nil or saved.specs ~= nil then
        local moved = click:SplitByClass(saved)
        if moved > 0 then fixed[#fixed + 1] = moved .. " binding(s) moved to their class" end
    end
    local dropped = 0
    for class, profile in pairs(saved.classes) do
        if type(class) ~= "string" or type(profile) ~= "table" then
            saved.classes[class], dropped = nil, dropped + 1
        else
            dropped = dropped + click:Normalize(profile)
            if type(profile.specs) ~= "table" then profile.specs = {} end
            for key, spec in pairs(profile.specs) do
                if type(key) ~= "string" or type(spec) ~= "table" then
                    profile.specs[key], dropped = nil, dropped + 1
                else
                    dropped = dropped + click:Normalize(spec)
                end
            end
        end
    end
    if dropped > 0 then fixed[#fixed + 1] = dropped .. " damaged binding(s)" end
    if #fixed > 0 then
        engine.Log:Warn(addonName, "settings.repair", "Repaired saved settings: " .. table.concat(fixed, ", ") .. ".")
    end
    return fixed
end
click.Repair = function(_, saved) return repair(saved) end

-- Talent groups ---------------------------------------------------------------------------------

-- Picks the binding profile for the active talent group. Returns true when it changed.
function click:UpdateSpec()
    if not self.db then return false end
    local key, label
    if self.db.perSpec then
        key, label = engine.Spec:Active()
        if not key then
            if not self.specWarned then
                self.specWarned = true
                print("AuroClick: the talent group is not known yet; the current bindings stay until it is.")
            end
            return false
        end
        self.specWarned = nil
        local specs = self:ClassProfile().specs
        if not specs[key] then specs[key] = self:NewProfile() end
        self:Normalize(specs[key])
    end
    local changed = self.specKey ~= key
    self.specKey, self.specLabel = key, label
    return changed
end

local function settingsChanged()
    click:UpdateSpec()
    click:ApplyPreset()
    click:Apply()
    click:Changed()
end

-- Warnings --------------------------------------------------------------------------------------

local REAL_SETS = { "general", "friendly", "hostile", "combat", "ooc" }

-- Target and Unit menu with no plain mouse click left (Clique 5.0.3 warns too).
function click:UnboundInteractions()
    local found = {}
    for _, set in ipairs(REAL_SETS) do
        for _, entry in ipairs(self:Entries(set)) do
            local _, num = self:ParseCombo(entry.combo)
            if type(num) == "number" and not self:IgnoredByBlizzard(entry.combo, entry.action, set) then
                found[entry.action.type] = true
            end
        end
    end
    local missing = {}
    if not found.target then missing[#missing + 1] = "Target" end
    if not found.togglemenu then missing[#missing + 1] = "Unit menu" end
    return missing
end

-- One chat line per new set of problems, so reloads and spellbook updates do not repeat it.
function click:WarnSilent()
    if not self.db or not self:IsRunning() then return end
    local index = self:KnownSpellIndex()
    local problems = {}
    for _, set in ipairs(REAL_SETS) do
        for _, entry in ipairs(self:Entries(set)) do
            local label = self:ComboLabel(entry.combo) .. " (" .. self.SET_LABELS[set] .. ")"
            if index and entry.action.type == "spell" and not self:SpellKnown(entry.action.spell, index) then
                problems[#problems + 1] = label .. ": " .. self:ActionLabel(entry.action) .. " is not learned"
            elseif self:IgnoredByBlizzard(entry.combo, entry.action, set) then
                problems[#problems + 1] = label .. ": Blizzard ignores " .. self:ActionLabel(entry.action)
                    .. " on a modified click"
            end
        end
    end
    local missing = self:UnboundInteractions()
    if #missing > 0 then
        problems[#problems + 1] = table.concat(missing, " and ") .. " is on no mouse click; bind it back in the editor"
    end
    local text = table.concat(problems, "; ")
    if text == (self.lastWarning or "") then return end
    self.lastWarning = text
    if text ~= "" then
        print("AuroClick: these bindings do nothing right now: " .. text
            .. ". Hover a frame and type /auro click check for details.")
    end
end

-- /auro click check -----------------------------------------------------------------------------
-- Resolves the hovered frame's bindings as Blizzard's secure click code does,
-- with Blizzard's helpers, so a binding that does nothing shows which step
-- fails. Read-only; never casts.

local BUTTONS = { left = "LeftButton", right = "RightButton", middle = "MiddleButton",
    button4 = "Button4", button5 = "Button5" }

local function show(value)
    if engine.IsSecret(value) then return "<restricted>" end
    return value == nil and "nil" or tostring(value)
end

local function hovered()
    local focus
    if type(GetMouseFoci) == "function" then
        local foci = GetMouseFoci()
        focus = type(foci) == "table" and foci[1] or nil
    elseif type(GetMouseFocus) == "function" then
        focus = GetMouseFocus()
    end
    for _ = 1, 6 do
        if not focus then return nil end
        if click.frames[focus] then return focus end
        local ok, parent = pcall(focus.GetParent, focus)
        focus = ok and parent or nil
    end
end

function click:Diagnose()
    local lines = {}
    local function add(text) lines[#lines + 1] = text end
    add(("On: %s; paused for Blizzard Click Casting: %s; in combat: %s; frames: %d"):format(
        show(self.active == true), show(self.nativeConflict == true), show(InCombatLockdown() and true or false),
        (function() local n = 0; for _ in pairs(self.frames) do n = n + 1 end; return n end)()))
    local frame = hovered()
    if not frame then
        add("Hover a unit frame AuroClick binds, then type /auro click check again.")
        return lines
    end
    local unit = frame:GetAttribute("unit")
    add(("Frame: %s; unit: %s; excluded: %s"):format(show(self:FrameName(frame)), show(unit),
        show(self:IsExcluded(frame))))
    if type(unit) == "string" and not engine.IsSecret(unit) then
        local okAssist, assist = pcall(UnitCanAssist, "player", unit)
        local okAttack, attack = pcall(UnitCanAttack, "player", unit)
        add(("Can assist: %s; can attack: %s"):format(okAssist and show(assist) or "error",
            okAttack and show(attack) or "error"))
    end
    local get = _G.SecureButton_GetModifiedAttribute
    for _, set in ipairs(REAL_SETS) do
        for _, entry in ipairs(self:Entries(set)) do
            local prefix, num, name = self:ParseCombo(entry.combo)
            local mouse = BUTTONS[name]
            if prefix and mouse then
                prefix = self.SECURE_PREFIX[prefix] or prefix
                local help = frame:GetAttribute(prefix .. "helpbutton" .. num)
                local harm = frame:GetAttribute(prefix .. "harmbutton" .. num)
                local line = ("%s [%s]: helpbutton=%s harmbutton=%s"):format(self:ComboLabel(entry.combo),
                    self.SET_LABELS[set], show(help), show(harm))
                if type(get) == "function" then
                    local button = mouse
                    if set == "friendly" and type(help) == "string" then button = help end
                    if set == "hostile" and type(harm) == "string" then button = harm end
                    local okType, kind = pcall(get, frame, "type", button, prefix)
                    local okSpell, spell = pcall(get, frame, "spell", button, prefix)
                    line = line .. ("; Blizzard reads type=%s spell=%s for %s"):format(
                        okType and show(kind) or "error", okSpell and show(spell) or "error", button)
                    -- As SecureUnitButton_OnClick: with Blizzard Click Casting it reads the
                    -- type before the remap and drops modified Target and menu clicks.
                    local okBefore, before = pcall(get, frame, "type", mouse, prefix)
                    if okBefore and C_ClickBindings and prefix ~= "" and not engine.IsSecret(before)
                        and (before == "target" or before == "menu" or before == "togglemenu") then
                        line = line .. " -- Blizzard drops this click (" .. before .. " on a modified click)."
                    end
                end
                if entry.action.type == "spell" and not self:SpellKnown(entry.action.spell) then
                    line = line .. " -- the spell is not learned."
                end
                add(line)
            end
        end
    end
    local hover = self.HoverState and self:HoverState(frame)
    add("Key and wheel bindings on this frame: " .. (hover and "yes" or "none"))
    return lines
end

-- Commands --------------------------------------------------------------------------------------

local SET_WORDS = { all = "general", general = "general", friendly = "friendly", hostile = "hostile",
    combat = "combat", ooc = "ooc", global = "global", anywhere = "global" }

local function say(text) print("AuroClick: " .. text) end

local function splitSet(word)
    local set, combo = word:match("^(%a+):(.+)$")
    if set then return SET_WORDS[set:lower()], combo end
    return "general", word
end

local function commandBind(rest)
    local word, kind, value = rest:match("^(%S+)%s+(%S+)%s*(.*)$")
    if not word then
        return say("use /auro click bind [all:|friendly:|hostile:|combat:|ooc:|anywhere:]<combo> "
            .. "<spell|item|macro|macrotext|target|togglemenu|focus|assist|none> [value], for example "
            .. "/auro click bind friendly:shift-left spell Flash Heal")
    end
    local set, combo = splitSet(word)
    if not set then return say("unknown set in '" .. word .. "'.") end
    local action, problem = click:MakeAction(kind, value)
    if not action then return say(problem) end
    local _, text = click:Bind(set, combo, action)
    say(text)
    click:Changed()
end

local function commandUnbind(rest)
    if rest == "" then return say("use /auro click unbind [set:]<combo>") end
    local set, combo = splitSet(rest)
    if set and click:Unbind(set, combo) then
        say("removed " .. click:ComboLabel(combo) .. " from " .. click.SET_LABELS[set] .. ".")
        click:Changed()
    else
        say("no binding on " .. rest .. ".")
    end
end

local function commandList()
    for _, set in ipairs(click.SETS) do
        local entries = click:Entries(set)
        if #entries > 0 then
            say(click.SET_LABELS[set] .. ":")
            for _, entry in ipairs(entries) do
                say("  " .. click:ComboLabel(entry.combo) .. " - " .. click:ActionLabel(entry.action)
                    .. (entry.isDefault and " (default)" or ""))
            end
        end
    end
end

local function onCommand(rest)
    local command, args = rest:match("^(%S*)%s*(.-)%s*$")
    command = (command or ""):lower()
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
    elseif command == "" or command == "editor" then
        click:OpenEditor()
    elseif command == "frames" then
        click:OpenEditor("frames")
    elseif command == "bind" then
        commandBind(args)
    elseif command == "unbind" then
        commandUnbind(args)
    elseif command == "bindings" then
        commandList()
    elseif command == "import" then
        local words = {}
        for word in args:lower():gmatch("%S+") do words[word] = true end
        local _, text = click:ImportNative(words.clear, words.replace)
        say(text)
    elseif command == "check" then
        for _, line in ipairs(click:Diagnose()) do say(line) end
    elseif command == "presets" then
        local _, text = click:ApplyPreset(true)
        say(text)
    elseif command == "exclude" or command == "include" then
        if args == "" then return say("use /auro click " .. command .. " <frame name>") end
        local _, text = click:SetExcluded(args, command == "exclude")
        say(text)
    else
        say("use /auro click editor, frames, bind, unbind, bindings, import [clear] [replace], check, presets, "
            .. "exclude <frame>, include <frame>, enable or disable.")
    end
end

-- Settings --------------------------------------------------------------------------------------

local function noNative() return not click:NativeAvailable() end

-- The Bindings section: what each click does, set by set, to check without
-- opening the editor. Built when the page draws, so it follows every change.
local SECTION_SETS = { "general", "friendly", "hostile", "combat", "ooc", "global" }

function click:BindingSummary(set)
    if not self.db then return {} end
    local index = self:KnownSpellIndex()
    local lines = {}
    for _, entry in ipairs(self:Entries(set)) do
        local action = self:ActionLabel(entry.action)
        local note
        if entry.isDefault then note = "default"
        elseif entry.action.type == "spell" and index and not self:SpellKnown(entry.action.spell, index) then
            note = "not learned"
        elseif self:IgnoredByBlizzard(entry.combo, entry.action, set) then note = "Blizzard ignores this click" end
        lines[#lines + 1] = "|cffffffff" .. self:ComboLabel(entry.combo) .. "|r   " .. action
            .. (note and ("  |cff808080(" .. note .. ")|r") or "")
    end
    return lines
end

local function bindingsIntro()
    if not click.db then return "" end
    local className = engine.SafeString((UnitClass("player")), "Your class")
    local whose = className .. "'s bindings" .. (click.db.perSpec and (", " .. (click.specLabel or "this talent group")) or "")
    local paused = click.nativeConflict and " Paused while Blizzard Click Casting has its own bindings." or ""
    return whose .. ". Add and remove them here; Bindings at the top of the page also records keys and takes "
        .. "spells dragged from the spellbook." .. paused
end

-- Editing on the page: a binding from choices (mouse buttons and the wheel;
-- keys need the editor's recording), and one to remove. The choices last
-- the session; only bindings are saved.
local CLICK_CHOICES = {
    { value = "left", label = "Left" }, { value = "right", label = "Right" },
    { value = "middle", label = "Middle" }, { value = "button4", label = "Mouse 4" },
    { value = "button5", label = "Mouse 5" }, { value = "wheelup", label = "Wheel up" },
    { value = "wheeldown", label = "Wheel down" },
}
local MOD_CHOICES = {
    { value = "", label = "None" }, { value = "shift-", label = "Shift" }, { value = "ctrl-", label = "Ctrl" },
    { value = "alt-", label = "Alt" }, { value = "shift-ctrl-", label = "Shift-Ctrl" },
    { value = "shift-alt-", label = "Shift-Alt" }, { value = "ctrl-alt-", label = "Ctrl-Alt" },
    { value = "shift-ctrl-alt-", label = "Shift-Ctrl-Alt" },
}
local pageForm = { button = "left", mods = "shift-", kind = "spell", spell = nil, value = "", set = "general",
    remove = nil, result = nil }
click.pageForm = pageForm

local function spellChoices()
    local list = {}
    for _, spell in ipairs((click:SearchSpells("", nil))) do
        list[#list + 1] = { value = spell.name, label = spell.name }
    end
    return list
end

local function actionChoices()
    local list = {}
    for _, choice in ipairs(click.ACTION_TYPES) do list[#list + 1] = choice end
    return list
end

local function setChoiceList()
    local list = {}
    for _, set in ipairs(click.SETS) do list[#list + 1] = { value = set, label = click.SET_LABELS[set] } end
    return list
end

local function picksSpell() return pageForm.kind == "spell" and #spellChoices() > 0 end
local function typesValue() return click.NEEDS_VALUE[pageForm.kind] == true and not picksSpell() end

-- Every binding of this class (or talent group) the player made, as "set|combo".
function click:RemovableBindings()
    local list = {}
    if not self.db then return list end
    for _, set in ipairs(SECTION_SETS) do
        for _, entry in ipairs(self:Entries(set)) do
            if not entry.isDefault then
                list[#list + 1] = { value = set .. "|" .. entry.combo, label = self:ComboLabel(entry.combo) .. ": "
                    .. self:ActionLabel(entry.action) .. " (" .. self.SET_LABELS[set] .. ")" }
            end
        end
    end
    return list
end

local function chosenRemoval()
    local list = click:RemovableBindings()
    for _, choice in ipairs(list) do
        if choice.value == pageForm.remove then return choice.value end
    end
    return list[1] and list[1].value or nil
end

function click:AddPageBinding()
    local value = pageForm.kind == "spell" and picksSpell() and (pageForm.spell or spellChoices()[1].value)
        or pageForm.value
    local action, problem = self:MakeAction(pageForm.kind, value)
    local ok, text = false, problem
    if action then ok, text = self:Bind(pageForm.set, pageForm.mods .. pageForm.button, action) end
    pageForm.result = text
    say(text)
    if ok and self.Editor then self.Editor:Refresh() end
    return ok
end

function click:RemovePageBinding()
    local chosen = chosenRemoval()
    if not chosen then return false end
    local set, combo = chosen:match("^(%a+)|(.+)$")
    local ok = set and self:Unbind(set, combo)
    pageForm.result = ok and ("Removed " .. self:ComboLabel(combo) .. " from " .. self.SET_LABELS[set] .. ".")
        or "That binding is already gone."
    pageForm.remove = nil
    say(pageForm.result)
    if ok and self.Editor then self.Editor:Refresh() end
    return ok
end

local function formRows(rows)
    local function field(name) return function() return pageForm[name] end end
    local function store(name) return function(value) pageForm[name] = value end end
    local list = {
        { type = "subheader", label = "Add a binding" },
        { type = "select", label = "Click", choices = CLICK_CHOICES, get = field("button"), set = store("button"),
          description = "For a keyboard key, record it in Bindings at the top of the page." },
        { type = "select", label = "Modifier", choices = MOD_CHOICES, get = field("mods"), set = store("mods") },
        { type = "select", label = "Action", choices = actionChoices, get = field("kind"), set = store("kind") },
        { type = "select", label = "Spell", choices = spellChoices, hidden = function() return not picksSpell() end,
          get = function() return pageForm.spell or (spellChoices()[1] or {}).value end, set = store("spell"),
          description = "Your learned spells. A spell bound by name casts its highest rank." },
        { type = "text", label = "Name, ID or macro text", hidden = function() return not typesValue() end,
          get = field("value"), set = store("value"), maxLetters = 255 },
        { type = "select", label = "Applies to", choices = setChoiceList, get = field("set"), set = store("set"),
          description = "Friendly and Hostile win over In and Out of combat, which win over All units. "
              .. "Anywhere takes the wheel over any unit in the world." },
        { type = "button", label = "Add binding", action = function() click:AddPageBinding() end,
          description = "Replaces what that click did in that set." },
        { type = "subheader", label = "Remove a binding",
          hidden = function() return #click:RemovableBindings() == 0 end },
        { type = "select", label = "Binding to remove", choices = function() return click:RemovableBindings() end,
          hidden = function() return #click:RemovableBindings() == 0 end, get = chosenRemoval,
          set = store("remove") },
        { type = "button", label = "Remove binding", hidden = function() return #click:RemovableBindings() == 0 end,
          action = function() click:RemovePageBinding() end,
          description = "A set-up class binding you remove stays removed." },
        { type = "note", label = "Bindings result", hidden = function() return pageForm.result == nil end,
          text = function() return pageForm.result or "" end },
    }
    for _, row in ipairs(list) do rows[#rows + 1] = row end
    return rows
end

local function setRows(rows)
    for _, set in ipairs(SECTION_SETS) do
        local function empty() return #click:BindingSummary(set) == 0 end
        rows[#rows + 1] = { type = "subheader", label = click.SET_LABELS[set], hidden = empty }
        rows[#rows + 1] = { type = "note", label = "Bindings " .. set, hidden = empty,
            text = function() return table.concat(click:BindingSummary(set), "\n") end }
    end
    return rows
end
local function paused() return click.nativeConflict == true end

local settings = {
    { type = "header", label = "General" },
    { type = "toggle", key = "perSpec", label = "Bindings per talent group",
      description = "Each talent group keeps its own bindings and switches with it. Off goes back to the shared "
          .. "bindings, unchanged.",
      apply = settingsChanged, safe = true },
    { type = "toggle", key = "tooltip", label = "Show bindings in unit tooltips",
      description = "Hovering a unit frame lists what each click does on that unit now. Unlearned spells are grey." },
    { type = "button", label = "Set up class bindings",
      description = "Binds your class's learned heals, cleanses, shields and buffs, talent spells included, to free "
          .. "clicks. Each class keeps its own bindings, and each talent group too with the option above. Never "
          .. "replaces your own; one you removed stays removed.",
      action = function() local _, text = click:ApplyPreset(true); say(text) end },
    { type = "button", label = "Manage frames",
      description = "Which unit frames take your clicks: AuroUI's, Blizzard's and addons such as oUF, ElvUI, Grid2 "
          .. "and Cell. Exclude a frame to keep its own clicks.",
      action = function() click:OpenEditor("frames") end },
    { type = "subheader", label = "Blizzard Click Casting", hidden = noNative },
    { type = "button", label = "Import Blizzard bindings", hidden = function() return noNative() or not paused() end,
      description = "Blizzard Click Casting has custom bindings, so AuroClick is paused. This copies them into All "
          .. "units; Blizzard's stay, so AuroClick stays paused.",
      action = function() local _, text = click:ImportNative(false); say(text) end },
    { type = "button", label = "Import and clear Blizzard bindings", confirm = true,
      hidden = function() return noNative() or not paused() end,
      description = "Import, then reset Blizzard Click Casting to its defaults so AuroClick resumes. Nothing is "
          .. "reset unless every binding was imported.",
      action = function() local _, text = click:ImportNative(true); say(text) end },
    { type = "note", label = "Blizzard Click Casting note", hidden = function() return noNative() or paused() end,
      text = "Blizzard Click Casting is at its defaults, so AuroClick handles clicks. If you add bindings there, "
          .. "AuroClick pauses and offers to import them." },
    { type = "header", label = "Bindings" },
    { type = "note", label = "Bindings intro", text = bindingsIntro },
}
formRows(settings)
setRows(settings)

-- Module ----------------------------------------------------------------------------------------

local function discover()
    if click.active then handle:Coalesce("discover", function() click:Discover() end, 0.2) end
end

local function onSpells()
    click:ForgetSpells()
    if not click.active then return end
    click:ApplyPreset()
    click:WarnSilent()
    if click.Editor then click.Editor:Refresh() end
end

engine:On("SpecChanged", function()
    if click.ready and click.db.perSpec and click:UpdateSpec() then
        click:ApplyPreset()
        click:Apply()
        click:Changed()
    end
end)

handle = engine:RegisterModule(addonName, {
    title = "Click Casting",
    minApi = 1,
    version = 1,
    enabledByDefault = false,
    secure = true,
    defaults = defaults,
    category = "Frames",
    command = "click",
    description = "Mouse buttons, the wheel and keys on AuroUI's, Blizzard's and other addons' unit frames.",
    settings = settings,
    conflicts = { "Clique", "Clicked", "VuhDo", "HealBot", "Cell" },
    about = "Click casting on unit frames: mouse buttons, the wheel and keys, with Shift, Ctrl and Alt. "
        .. "Turning this off gives every frame its own clicks back after combat.",
    controls = {
        { label = function() return "Bindings" end, action = function() click:OpenEditor() end,
          description = "Record a click, the wheel or a key, choose a spell or action, and pick where it works. "
              .. "Plain left click targets and right click opens the unit menu unless you change them." },
    },
    selfTest = function(add)
        if click.nativeConflict then
            add("warn", "Paused: Blizzard's own click casting is on.")
        end
        local n = 0
        for _ in pairs(click.frames or {}) do n = n + 1 end
        add("pass", string.format("%d frames take click bindings.", n))
    end,
    setup = function(saved)
        repair(saved)
        db = saved
        click.db, click.handle = saved, handle
        click:UpdateSpec()
        click.ready = true
    end,
    onEnable = function()
        click.active = true
        handle:RegisterEvent("GROUP_ROSTER_UPDATE", discover)
        handle:RegisterEvent("PLAYER_ENTERING_WORLD", discover)
        handle:RegisterEvent("ADDON_LOADED", discover)
        handle:RegisterEvent("SPELLS_CHANGED", onSpells)
        handle:RegisterEvent("LEARNED_SPELL_IN_TAB", onSpells)
        handle:Ticker("standard", 1, function() click:SyncStandard() end)
        click:InstallTooltip()
        click:CheckNative()
        click:UpdateSpec()
        click:ApplyPreset()
        click:Discover()
        click:WarnSilent()
        click:Changed()
    end,
    onDisable = function()
        click.active = false
        click:Sync()
        click:Changed()
    end,
    onProfile = function(saved)
        repair(saved)
        db = saved
        click.db = saved
        click.specKey = nil
        click:UpdateSpec()
        if click.active then click:ApplyPreset() end
        click:Apply()
        if click.Editor then click.Editor:OnProfile() end
        engine:RefreshOptions()
    end,
    onCommand = onCommand,
})

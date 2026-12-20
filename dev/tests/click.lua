-- M8: AuroClick. Combos and actions; attributes written on unit buttons and
-- restored exactly (off, excluded, unregistered); Friendly and Hostile through
-- Blizzard's remap with the Target and menu fix; In combat and Out of combat
-- through the state driver; keys and the wheel on hover; Anywhere bindings;
-- frame sources (AuroEngine's registry, Blizzard's frames, ClickCastFrames,
-- ClickCastHeader, addon lists); Blizzard Click Casting pause and import;
-- presets for Forever's classes; per talent group sets; profiles; tooltips;
-- commands; the editor; repair; changes in combat wait.
-- Usage: lua dev/tests/click.lua
local unpack = table.unpack or unpack
local client = dofile("dev/tests/support/client.lua")

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
local state = { combat = false, errors = {}, output = {}, overrides = {}, wraps = {}, group = 1, groups = 2,
    resets = 0, now = 100 }
env.print = function(message) state.output[#state.output + 1] = message end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return state.now end
local timers = {}
local function timer(_, fn)
    local t = { fn = fn }
    function t.Cancel() t.cancelled = true end
    timers[#timers + 1] = t
    return t
end
env.C_Timer = { After = function() end, NewTimer = timer, NewTicker = timer }
local function runTimers()
    local list = timers
    timers = {}
    for _, t in ipairs(list) do if not t.cancelled then t.fn() end end
end
env.hooksecurefunc = function(object, method, hook)
    if type(object) == "string" then object, method, hook = env, object, method end
    local original = object[method]
    rawset(object, method, function(...)
        local result = { original(...) }
        hook(...)
        return unpack(result)
    end)
end
env.C_AddOns = { IsAddOnLoaded = function() return false end }
env.IsShiftKeyDown, env.IsControlKeyDown, env.IsAltKeyDown = function() return state.shift end,
    function() return state.ctrl end, function() return state.alt end

-- Units and the player.
env.UnitClass = function(unit) if unit == "player" then return "Priest", "PRIEST" end end
local reactions = { party1 = "friendly", target = "hostile" }
env.UnitCanAssist = function(_, unit) return reactions[unit] == "friendly" end
env.UnitCanAttack = function(_, unit) return reactions[unit] == "hostile" end
env.C_SpecializationInfo = { GetActiveSpecGroup = function() return state.group end }
env.GetNumSpecGroups = function() return state.groups end

-- Spells: what the client knows by ID, and what the spellbook holds.
local SPELLS = { [2061] = "Flash Heal", [2050] = "Lesser Heal", [2060] = "Greater Heal", [2054] = "Heal",
    [139] = "Renew", [527] = "Dispel Magic", [528] = "Cure Disease", [552] = "Abolish Disease",
    [17] = "Power Word: Shield", [10060] = "Power Infusion", [2006] = "Resurrection",
    [1243] = "Power Word: Fortitude", [21562] = "Prayer of Fortitude", [976] = "Shadow Protection",
    [14752] = "Divine Spirit", [10917] = "Flash Heal", [585] = "Smite",
    [1022] = "Blessing of Protection", [20217] = "Blessing of Kings" }
local book = { { 2050, "Lesser Heal" }, { 139, "Renew" }, { 17, "Power Word: Shield" }, { 585, "Smite" } }
env.C_Spell = { GetSpellInfo = function(id) if SPELLS[id] then return { name = SPELLS[id], iconID = 1 } end end }
env.Enum = {
    SpellBookItemType = { Spell = 1, Flyout = 4 }, SpellBookSpellBank = { Player = 0 },
    ClickBindingType = { Spell = 1, Macro = 2, Interaction = 3, PetAction = 4 },
    ClickBindingInteraction = { Target = 1, OpenContextMenu = 2 },
    TooltipDataType = { Unit = 2 },
}
env.C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #book } end,
    GetSpellBookItemInfo = function(slot)
        local spell = book[slot]
        if spell then return { itemType = 1, spellID = spell[1], name = spell[2], isPassive = false, isOffSpec = false } end
    end,
}

-- Blizzard Click Casting: its profile is state.native.
state.native = { { button = "LeftButton", modifiers = 0, type = 3, actionID = 1 },
    { button = "RightButton", modifiers = 0, type = 3, actionID = 2 } }
env.C_ClickBindings = {
    GetProfileInfo = function() return state.native end,
    GetStringFromModifiers = function(value)
        local words = {}
        if value % 2 == 1 then words[#words + 1] = "SHIFT" end
        if math.floor(value / 2) % 2 == 1 then words[#words + 1] = "CTRL" end
        if math.floor(value / 4) % 2 == 1 then words[#words + 1] = "ALT" end
        if value >= 8 then words[#words + 1] = "META" end
        return table.concat(words, "-")
    end,
    ResetCurrentProfile = function()
        state.resets = state.resets + 1
        state.native = { { button = "LeftButton", modifiers = 0, type = 3, actionID = 1 },
            { button = "RightButton", modifiers = 0, type = 3, actionID = 2 } }
    end,
    SetProfileByInfo = function(info) state.native = info end,
}
env.GetMacroInfo = function(id) if id == 3 then return "Heal Macro" end end

-- Secure handlers: wraps are recorded; state drivers are run by setMode.
env.SecureHandlerWrapScript = function(frame, script, owner, body)
    state.wraps[#state.wraps + 1] = { frame = frame, script = script, owner = owner, body = body }
end
env.SecureHandlerExecute = function(owner) owner.executed = (owner.executed or 0) + 1 end
env.SecureHandlerSetFrameRef = function(owner, name, frame)
    owner.refs = owner.refs or {}
    owner.refs[name] = frame
end
env.SetOverrideBindingClick = function(owner, _, key, button, click)
    state.overrides[key] = { owner = owner, button = button, click = click }
end
env.ClearOverrideBindings = function(owner)
    for key, binding in pairs(state.overrides) do if binding.owner == owner then state.overrides[key] = nil end end
end
env.GetMouseFoci = function() return { state.focus } end

local postCalls = {}
env.TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn)
    postCalls[kind] = postCalls[kind] or {}
    table.insert(postCalls[kind], fn)
end }

client.methods.IsObjectType = function(self, kind) return self.kind == kind end
client.methods.IsProtected = function(self) return self.protected ~= false end
client.methods.SetWordWrap = function() end
client.methods.EnableKeyboard = function(self, on) self.keyboard = on end
local created = client.install(env)
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
local secret = setmetatable({}, { __tostring = function() return "secret" end })
env.LibStub = function(name, silent)
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function(value) return value == secret end, CanAccessTable = function() return true end } }
end

-- A secure unit button as unit frame addons make them.
local function button(name, unit, parent)
    local frame = client.widget("Button", name, parent or env.UIParent)
    frame:SetAttribute("unit", unit)
    if name then env[name] = frame end
    return frame
end
-- Blizzard's own unit frames, found by name.
env.PlayerFrame = button("PlayerFrame", "player")
env.PlayerFrame:SetAttribute("type1", "target")
env.PlayerFrame:SetAttribute("*type2", "togglemenu")
env.CompactRaidFrame1 = button("CompactRaidFrame1", "raid1")

local function load(path, addon, namespace)
    local chunk
    if setfenv then
        chunk = assert(loadfile(path))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile(path, "t", env))
    end
    chunk(addon, namespace)
end
local engine, click = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
-- AuroFrames' frames register before AuroClick loads.
local auroPlayer = button("AuroFramesPlayer", "player")
local auroParty = button("AuroFramesParty1", "party1")
assert(engine.ClickFrames:Register("AuroFrames", auroPlayer))
assert(engine.ClickFrames:Register("AuroFrames", auroParty))
for _, file in ipairs({ "Bindings", "Apply", "Hover", "Header", "Sources", "Native", "Spells", "Presets", "Tooltip",
    "Editor", "Core" }) do
    load("AuroClick/" .. file .. ".lua", "AuroClick", click)
end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
local function fire(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end
local function endCombat()
    state.combat = false
    fire("PLAYER_REGEN_ENABLED")
end
local function attr(frame, key) return frame:GetAttribute(key) end
local function said(pattern)
    for _, line in ipairs(state.output) do if tostring(line):find(pattern) then return true end end
    return false
end
-- Runs a state driver change as the restricted CONDITION snippet does.
local function setMode(mode)
    for _, frame in ipairs(created) do
        if frame.drivers and frame.drivers.auroclick and frame:GetAttribute("ac-condition-enabled") then
            local target = frame.refs.target
            for i = 1, frame:GetAttribute("ac-count") do
                target:SetAttribute(frame:GetAttribute("ac-attribute" .. i), frame:GetAttribute(mode .. i))
            end
            frame:SetAttribute("state-auroclick", mode)
        end
    end
end

-- Combos and actions ----------------------------------------------------------------------------

do
    local prefix, num, name, combo = click:ParseCombo("Ctrl-Shift-Left")
    assert(prefix == "shift-ctrl-" and num == 1 and name == "left" and combo == "shift-ctrl-left")
    assert(click.SECURE_PREFIX[prefix] == "ctrl-shift-", "Blizzard reads alt-ctrl-shift order")
    assert(select(2, click:ParseCombo("alt-key-f")) == "-acf" and click:IsKeyCombo("wheelup"))
    assert(not click:ParseCombo("shift-shift-left") and not click:ParseCombo("left-") and not click:ParseCombo("key-%"))
    assert(click:HoverKey("shift-ctrl-key-f") == "CTRL-SHIFT-F")
    assert(click:HoverKey("alt-wheeldown") == "ALT-MOUSEWHEELDOWN" and select(2, click:HoverKey("key-minus")) == "acminus")
    assert(click:HoverKey("key-numpad1") == "NUMPAD1" and click:HoverKey("key-minus") == "-")
    assert(click:ComboLabel("shift-ctrl-button4") == "Shift-Ctrl-Mouse 4" and click:ComboLabel("alt-key-f") == "Alt-F")
    state.shift = true
    assert(click:ComboFromClick("RightButton") == "shift-right" and click:ComboFromKey("-") == "shift-key-minus")
    assert(click:ComboFromWheel(-1) == "shift-wheeldown" and click:ComboFromKey("LSHIFT") == nil)
    state.shift = nil
    local action = click:MakeAction("spell", " 139 ")
    assert(action.type == "spell" and action.spell == 139)
    action = click:MakeAction("macrotext", "/cast Renew")
    assert(action.type == "macro" and action.macrotext == "/cast Renew" and click:IsValidAction(action))
    assert(not click:MakeAction("spell", "") and not click:MakeAction("cast", "x") and not click:MakeAction("item", "1.5"))
    assert(click:MakeAction("target").type == "target" and not click:IsValidAction({ type = "macrotext" }))
end

-- Off by default; AuroFrames' frames are known ------------------------------------------------

assert(not engine:IsModuleEnabled("AuroClick"), "off until turned on, as AuroUI's other modules")
assert(click.frames[auroPlayer] and click.frames[auroParty], "frames from AuroEngine's registry")
assert(attr(auroPlayer, "type1") == nil, "nothing written while off")
assert(env.ClickCastHeader and click.Header:Owned(), "AuroClick provides ClickCastHeader when nobody else does")
assert(type(env.ClickCastFrames) == "table" and click.ownsClickCastFrames)

-- On: defaults, presets and Blizzard's frames ---------------------------------------------------

assert(engine:SetModuleEnabled("AuroClick", true))
assert(click.active and click:IsRunning() and not click.nativeConflict)
local selfTest = dofile("dev/tests/support/selftest.lua")
assert(selfTest(engine, "AuroClick"):find("^pass %d+ frames take click bindings%.$"), selfTest(engine, "AuroClick"))
click.nativeConflict = true
assert(selfTest(engine, "AuroClick"):find("^warn Paused: Blizzard's own click casting is on%."), "the pause is named")
click.nativeConflict = false
assert(click.frames[env.PlayerFrame] and click.sources[env.PlayerFrame].blizzard, "Blizzard's frames by name")
assert(click.frames[env.CompactRaidFrame1], "compact raid frames")
assert(attr(auroPlayer, "type1") == "target" and attr(auroPlayer, "type2") == "togglemenu", "left Target, right Unit menu")
-- The priest preset, learned spells only, matched by name.
local friendly = click:Set("friendly")
assert(friendly["shift-left"].spell == "Lesser Heal", "Flash Heal is not learned; Lesser Heal is the fallback")
assert(friendly["ctrl-left"] == nil, "Lesser Heal already fills a slot in this set")
assert(friendly["shift-right"].spell == "Renew" and friendly["middle"].spell == "Power Word: Shield")
assert(friendly["ctrl-right"] == nil and click:Set("ooc")["alt-right"] == nil, "unlearned spells are skipped")
assert(said("Added %d+ Priest binding"), "the first fill says what it added")
-- Friendly through the remap; with Blizzard Click Casting the plain type is blank.
assert(attr(auroParty, "shift-helpbutton1") == "acfriendly1" and attr(auroParty, "shift-type1") == "")
assert(attr(auroParty, "shift-type-acfriendly1") == "spell" and attr(auroParty, "shift-spell-acfriendly1") == "Lesser Heal")
-- Middle had nothing in All units: a blank type and no fallback.
assert(attr(auroParty, "helpbutton3") == "acfriendly3" and attr(auroParty, "harmbutton3") == nil)
assert(#state.errors == 0, tostring(state.errors[1]))

-- Bindings: write, replace, remove and restore exactly -------------------------------------------

do
    local ok, message = click:Bind("general", "ctrl-middle", { type = "spell", spell = "Smite" })
    assert(ok and message:find("Ctrl%-Middle") and attr(auroPlayer, "ctrl-type3") == "spell")
    assert(attr(auroPlayer, "ctrl-spell3") == "Smite" and attr(auroPlayer, "ctrl-helpbutton3") == false)
    ok, message = click:Bind("general", "shift-alt-middle", { type = "spell", spell = 999999 })
    assert(ok and message:find("not in your spellbook"))
    assert(click:Unbind("general", "shift-alt-middle") and attr(auroPlayer, "alt-shift-type3") == nil)
    -- A modified Target on All units: Blizzard ignores it, and says so.
    ok, message = click:Bind("general", "shift-button4", { type = "target" })
    assert(ok and message:find("ignore"))
    assert(click:Unbind("general", "shift-button4") and not click:Unbind("general", "shift-button4"))
    -- Replacing a default; the attribute PlayerFrame had comes back on Unbind.
    assert(click:Bind("general", "right", { type = "spell", spell = "Renew" }))
    assert(attr(env.PlayerFrame, "type2") == "spell" and attr(env.PlayerFrame, "*type2") == "togglemenu")
    assert(click:Unbind("general", "right") and attr(env.PlayerFrame, "type2") == "togglemenu")
    -- Macros: a saved macro wins over text, so text clears the name.
    assert(click:Bind("general", "button5", { type = "macro", macrotext = "/cast Renew" }))
    assert(attr(auroPlayer, "type5") == "macro" and attr(auroPlayer, "macro5") == "" and attr(auroPlayer, "macrotext5") == "/cast Renew")
    assert(click:Unbind("general", "button5") and attr(auroPlayer, "macrotext5") == nil)
    assert(not click:Bind("nowhere", "left", { type = "target" }) and not click:Bind("general", "left", { type = "spell" }))
    assert(not click:Bind("general", "nose", { type = "target" }))
end

-- Hostile: the harm remap; the friendly fallback keeps All units ---------------------------------

do
    assert(click:Bind("general", "ctrl-left", { type = "spell", spell = "Smite" }))
    assert(click:Bind("hostile", "ctrl-left", { type = "spell", spell = "Dispel Magic" }))
    assert(attr(auroParty, "ctrl-harmbutton1") == "achostile1" and attr(auroParty, "ctrl-spell-achostile1") == "Dispel Magic")
    assert(attr(auroParty, "ctrl-type1") == "spell" and attr(auroParty, "ctrl-spell1") == "Smite", "All units for friends")
    -- Over a Target default the type is blanked and the other reaction falls back to Target.
    assert(click:Bind("friendly", "left", { type = "spell", spell = "Renew" }))
    assert(attr(auroParty, "type1") == "" and attr(auroParty, "helpbutton1") == "acfriendly1")
    assert(attr(auroParty, "harmbutton1") == "acfallback1" and attr(auroParty, "type-acfallback1") == "target")
    assert(click:Unbind("friendly", "left") and attr(auroParty, "type1") == "target" and not attr(auroParty, "harmbutton1"))
    assert(click:Unbind("hostile", "ctrl-left") and click:Unbind("general", "ctrl-left"))
    assert(attr(auroParty, "ctrl-harmbutton1") == nil and attr(auroParty, "ctrl-type1") == nil)
end

-- In combat and Out of combat: the state driver --------------------------------------------------

do
    assert(click:Bind("combat", "alt-left", { type = "spell", spell = "Power Word: Shield" }))
    assert(click:Bind("ooc", "alt-left", { type = "spell", spell = "Renew" }))
    local state1 = click.states[auroPlayer]
    assert(state1.controller and state1.controller.drivers.auroclick == "[combat] combat; ooc")
    assert(attr(auroPlayer, "alt-spell1") == "Renew", "out of combat now")
    setMode("combat")
    assert(attr(auroPlayer, "alt-spell1") == "Power Word: Shield", "the driver swaps in combat")
    setMode("ooc")
    assert(attr(auroPlayer, "alt-spell1") == "Renew")
    assert(click:Unbind("combat", "alt-left") and click:Unbind("ooc", "alt-left"))
    assert(attr(auroPlayer, "alt-spell1") == nil and not state1.controller:GetAttribute("ac-condition-enabled"))
end

-- Keys and the wheel on hover ------------------------------------------------------------------

do
    state.wraps = {}
    assert(click:Bind("general", "key-f", { type = "spell", spell = "Renew" }))
    assert(click:Bind("friendly", "shift-wheelup", { type = "spell", spell = "Lesser Heal" }))
    local hover = click:HoverState(auroPlayer)
    assert(hover and hover.button.parent == auroPlayer and hover.button:GetAttribute("useparent-unit") == true)
    assert(hover.owner:GetAttribute("enabled") == true and hover.owner:GetAttribute("ooc-count") == 2)
    local keys = {}
    for i = 1, 2 do keys[hover.owner:GetAttribute("ooc-key" .. i)] = hover.owner:GetAttribute("ooc-click" .. i) end
    assert(keys.F == "acf" and keys["SHIFT-MOUSEWHEELUP"] == "acwheelup")
    assert(hover.button:GetAttribute("type-acf") == "spell" and hover.button:GetAttribute("spell-acf") == "Renew")
    assert(hover.button:GetAttribute("shift-helpbutton-acwheelup") == "acfriendlyacwheelup")
    local scripts = {}
    for _, wrap in ipairs(state.wraps) do if wrap.frame == auroPlayer then scripts[wrap.script] = true end end
    assert(scripts.OnEnter and scripts.OnLeave and scripts.OnHide, "secure hover wrappers")
    assert(attr(auroPlayer, "type-acf") == nil, "keys go on the proxy, not the frame")
    assert(click:Unbind("general", "key-f") and click:Unbind("friendly", "shift-wheelup"))
    assert(hover.button:GetAttribute("type-acf") == nil and hover.owner:GetAttribute("enabled") == false)
end

-- Anywhere: keys on the mouseover unit ------------------------------------------------------------

do
    local ok, message = click:Bind("global", "left", { type = "target" })
    assert(not ok and message:find("keys and the wheel"), "mouse clicks in the world stay the game's")
    assert(click:Bind("global", "ctrl-key-g", { type = "spell", spell = "Renew" }))
    local global = click:GlobalState()
    assert(global.button:GetAttribute("unit") == "mouseover" and global.button:GetAttribute("ctrl-spell-acg") == "Renew"
        and global.button:GetAttribute("ctrl-type-acg") == "spell" and global.button:GetAttribute("spell-acg") == nil)
    -- As Blizzard's Frame:GetAttribute(prefix, name, suffix) resolves it with
    -- Ctrl held: the modified name first, never the bare "type-acg".
    local function resolve(frame, prefix, name, suffix)
        for _, key in ipairs({ prefix .. name .. suffix, "*" .. name .. suffix, prefix .. name .. "*",
            "*" .. name .. "*", name }) do
            local value = frame:GetAttribute(key)
            if value ~= nil then return value end
        end
    end
    assert(resolve(global.button, "ctrl-", "type", "-acg") == "spell", "Ctrl-G resolves to the spell")
    assert(resolve(global.button, "ctrl-", "spell", "-acg") == "Renew")
    assert(state.overrides["CTRL-G"] and state.overrides["CTRL-G"].button == "AuroClickGlobal")
    assert(state.overrides["CTRL-G"].click == "acg" and attr(auroPlayer, "ctrl-type-acg") == nil)
    assert(click:Unbind("global", "ctrl-key-g") and state.overrides["CTRL-G"] == nil)
    assert(global.button:GetAttribute("ctrl-spell-acg") == nil)
end

-- Changes in combat wait --------------------------------------------------------------------------

do
    state.combat = true
    local ok, message = click:Bind("general", "middle", { type = "focus" })
    assert(ok and message:find("after combat") and attr(auroPlayer, "type3") ~= "focus", "secure frames are left alone in combat")
    endCombat()
    assert(attr(auroPlayer, "type3") == "focus")
    assert(click:Unbind("general", "middle"))
end

-- Exclusions ------------------------------------------------------------------------------------

do
    local ok = click:SetExcluded("AuroFramesPlayer", true)
    assert(ok and click:IsExcluded(auroPlayer) and attr(auroPlayer, "type1") == nil and attr(auroPlayer, "shift-type1") == nil)
    assert(attr(auroParty, "shift-helpbutton1") == "acfriendly1", "other frames keep their bindings")
    assert(click:SetExcluded("AuroFramesPlayer", false) and attr(auroPlayer, "type1") == "target")
    assert(not click:SetExcluded("", true))
    local list = click:FrameList()
    local found
    for _, entry in ipairs(list) do if entry.frame == env.PlayerFrame then found = entry end end
    assert(found and found.sources[1] == "Blizzard" and found.named)
end

-- Sources: unregistering, ClickCastFrames, addon lists, explicit -----------------------------------

do
    assert(engine.ClickFrames:Unregister("AuroFrames", auroParty))
    assert(not click.frames[auroParty] and attr(auroParty, "type1") == nil and attr(auroParty, "shift-helpbutton1") == nil,
        "a frame that leaves gets its attributes back")
    assert(engine.ClickFrames:Register("AuroFrames", auroParty) and attr(auroParty, "type1") == "target")
    local addonFrame = button("SomeAddonFrame", "party2")
    env.ClickCastFrames[addonFrame] = true
    assert(click.frames[addonFrame] and attr(addonFrame, "type1") == "target", "new ClickCastFrames entries at once")
    env.ClickCastFrames[addonFrame] = nil
    rawset(env.ClickCastFrames, addonFrame, nil)
    click:SyncStandard()
    assert(not click.frames[addonFrame] and attr(addonFrame, "type1") == nil, "removals are polled")
    local insecure = client.widget("Frame", "NotAButton")
    assert(not click:RegisterFrame(insecure), "only secure buttons")
    local protected = button("UnprotectedButton", "party3")
    protected.protected = false
    assert(not click:RegisterFrame(protected))
    local ouf = button("oUF_Party1", "party1")
    env.oUF = { objects = { ouf } }
    click:SyncStandard()
    assert(click.frames[ouf] and click.sources[ouf].oUF)
    env.oUF = { objects = {} }
    click:SyncStandard()
    assert(not click.frames[ouf])
    env.oUF = nil
    local mine = button("MyFrame", "focus")
    assert(env.AuroClick == click and env.AuroClick:RegisterFrame(mine) and attr(mine, "type1") == "target")
    assert(click:UnregisterFrame(mine) and attr(mine, "type1") == nil)
    local counts = click:CountBySource()
    assert(counts.auroui == 2 and counts.blizzard >= 2)
end

-- ClickCastHeader: frames made in combat ---------------------------------------------------------

do
    assert(click:Bind("combat", "shift-middle", { type = "spell", spell = "Renew" }))
    local header = env.ClickCastHeader
    local setup = header:GetAttribute("ac-setup")
    assert(setup:find('"shift-type3"', 1, true) and setup:find('"Renew"', 1, true), "the combat bindings as a snippet")
    assert(header:GetAttribute("clickcast_register"):find("export_register", 1, true))
    -- Restricted snippets may only call Blizzard's frame handle methods
    -- (RestrictedFrames.lua): there is no WrapScript in restricted code, so
    -- keys on a frame made in combat go through Clique's clickcast_onenter.
    local HANDLE = {}
    for name in ("GetName GetID IsShown IsVisible GetWidth GetHeight GetScale GetEffectiveScale GetRect "
        .. "GetFrameLevel GetFrameStrata IsObjectType IsProtected GetAttribute GetFrameRef GetEffectiveAttribute "
        .. "GetChildren GetChildList GetParent IsUnderMouse Show Hide SetAttribute ClearBindings ClearBinding "
        .. "SetBindingClick SetBinding SetBindingSpell SetBindingMacro SetBindingItem SetParent Run RunFor "
        .. "RunAttribute ChildUpdate CallMethod"):gmatch("%a+") do HANDLE[name] = true end
    local H = click.Header
    for label, body in pairs({ register = H.REGISTER, unregister = H.UNREGISTER, enter = H.CC_ENTER,
        leave = H.CC_LEAVE, refresh = click.HOVER_REFRESH, condition = click.CONDITION,
        hoverEnter = click.HOVER_ENTER, hoverLeave = click.HOVER_LEAVE }) do
        for method in body:gmatch(":(%a+)%(") do
            assert(HANDLE[method], label .. " calls " .. method .. ", which restricted frame handles do not have")
        end
    end
    assert(H.REGISTER:find('button:SetAttribute("clickcast_onenter"', 1, true))
    -- A header child registering itself (restricted code exports it).
    local child = button("GridChild1", "raid2")
    header.scripts.OnAttributeChanged(header, "export_register", child)
    assert(click.frames[child] and click.sources[child].header and attr(child, "type1") == "target")
    header.scripts.OnAttributeChanged(header, "export_unregister", child)
    assert(not click.frames[child] and attr(child, "type1") == nil)
    -- An excluded name is skipped in the snippet too.
    click:SetExcluded("GridChild2", true)
    assert(header:GetAttribute("ac-setup"):find('name == "GridChild2"', 1, true))
    click:SetExcluded("GridChild2", false)
    assert(click:Unbind("combat", "shift-middle"))
    setup = header:GetAttribute("ac-setup")
    assert(not setup:find('"shift-spell3"', 1, true) and setup:find('"type1", "target"', 1, true),
        "All units and the reaction sets are replayed too")
end

-- The page's Bindings section: each set's clicks, to check them in place --------------------------

do
    local rows, byLabel = engine.modules.AuroClick.options.settings, {}
    for _, row in ipairs(rows) do byLabel[row.label] = row end
    assert(byLabel.Bindings and byLabel.Bindings.type == "header", "a Bindings section")
    assert(byLabel["Bindings intro"].text():find("^Priest's bindings"))
    local general = byLabel["Bindings general"].text()
    assert(general:find("Left|r   Target unit  |cff808080(default)", 1, true), general)
    assert(not byLabel["All units"].hidden(), "All units always has the defaults")
    -- A set with nothing in it is left out.
    assert(next(click:Set("global")) == nil and byLabel["Anywhere (mouseover)"].hidden())
    assert(click:Bind("global", "key-g", { type = "spell", spell = "Greater Heal" }))
    assert(not byLabel["Anywhere (mouseover)"].hidden())
    assert(byLabel["Bindings global"].text() == "|cffffffffG|r   Greater Heal  |cff808080(not learned)|r")
    assert(click:Unbind("global", "key-g"))
    -- Editing on the page: a binding from the choices, then removed again.
    local form = click.pageForm
    assert(byLabel.Click.type == "select" and byLabel["Add binding"].type == "button")
    form.button, form.mods, form.kind, form.set, form.value = "middle", "ctrl-", "target", "friendly", ""
    assert(click:AddPageBinding(), form.result)
    assert(click:Set("friendly")["ctrl-middle"].type == "target" and form.result:find("^Bound Ctrl%-Middle"))
    assert(byLabel["Binding to remove"].get() ~= nil and not byLabel["Remove binding"].hidden())
    local found
    for _, choice in ipairs(click:RemovableBindings()) do
        if choice.value == "friendly|ctrl-middle" then found = choice end
    end
    assert(found and found.label == "Ctrl-Middle: Target unit (Friendly units)", found and found.label)
    byLabel["Binding to remove"].set("friendly|ctrl-middle")
    assert(click:RemovePageBinding() and click:Set("friendly")["ctrl-middle"] == nil)
    -- A typed item; a mouse click is refused in Anywhere.
    form.kind, form.value, form.set = "item", "Hearthstone", "general"
    assert(byLabel["Name, ID or macro text"].hidden() == false and byLabel.Spell.hidden())
    assert(click:AddPageBinding() and click:Set("general")["ctrl-middle"].item == "Hearthstone")
    assert(click:Unbind("general", "ctrl-middle"))
    form.set = "global"
    assert(not click:AddPageBinding() and form.result:find("^Anywhere bindings"))
    form.kind, form.set, form.result = "spell", "general", nil
end

-- Tooltips ---------------------------------------------------------------------------------------

do
    local lines = click:TooltipLines("party1", false)
    local byLabel = {}
    for _, line in ipairs(lines) do byLabel[line.label] = line end
    assert(byLabel["Shift-Left"] and byLabel["Shift-Left"].action == "Lesser Heal", "friendly bindings on a friend")
    assert(not byLabel.Left, "defaults are left out")
    assert(click:Bind("general", "button4", { type = "spell", spell = "Flash Heal" }))
    lines = click:TooltipLines("target", false)
    byLabel = {}
    for _, line in ipairs(lines) do byLabel[line.label] = line end
    assert(byLabel["Mouse 4"].inactive and byLabel["Mouse 4"].note == "not learned")
    assert(not byLabel["Shift-Left"], "friendly bindings not on an enemy")
    -- The tooltip post-call adds the lines on a managed frame.
    local added = {}
    env.GameTooltip.GetOwner = function() return auroParty end
    env.GameTooltip.AddLine = function(_, text) added[#added + 1] = text end
    env.GameTooltip.AddDoubleLine = function(_, left, right) added[#added + 1] = left .. "=" .. right end
    for _, fn in ipairs(postCalls[2] or {}) do fn(env.GameTooltip) end
    assert(added[1] == "Click casting" and #added >= 3)
    engine:SetOption("AuroClick", "tooltip", false)
    added = {}
    for _, fn in ipairs(postCalls[2] or {}) do fn(env.GameTooltip) end
    assert(#added == 0, "the tooltip setting")
    engine:SetOption("AuroClick", "tooltip", true)
    assert(click:Unbind("general", "button4"))
end

-- Warnings and check ---------------------------------------------------------------------------

do
    state.output = {}
    click.lastWarning = nil
    assert(click:Bind("general", "left", { type = "none" }))
    local missing = click:UnboundInteractions()
    assert(missing[1] == "Target" and #missing == 1, "Clique 5.0.3's warning")
    click:WarnSilent()
    assert(said("Target is on no mouse click"))
    state.output = {}
    click:WarnSilent()
    assert(#state.output == 0, "said once")
    assert(click:Unbind("general", "left") and #click:UnboundInteractions() == 0)
    state.focus = nil
    local lines = click:Diagnose()
    assert(lines[2]:find("Hover a unit frame"))
    state.focus = client.widget("Frame", nil, auroParty)
    lines = click:Diagnose()
    assert(lines[2]:find("AuroFramesParty1") and lines[3]:find("Can assist: true"))
end

-- Blizzard Click Casting: pause and import ---------------------------------------------------------

do
    state.output = {}
    state.native = { { button = "LeftButton", modifiers = 0, type = 3, actionID = 1 },
        { button = "RightButton", modifiers = 0, type = 3, actionID = 2 },
        { button = "LeftButton", modifiers = 2, type = 1, actionID = 139 },
        { button = "MiddleButton", modifiers = 1, type = 2, actionID = 3 },
        { button = "Button4", modifiers = 8, type = 1, actionID = 17 },
        { button = "Button5", modifiers = 0, type = 4, actionID = 1 } }
    env.C_ClickBindings.SetProfileByInfo(state.native)
    assert(click.nativeConflict and not click:IsRunning(), "paused while Blizzard has custom bindings")
    assert(said("paused") and attr(auroPlayer, "type1") == nil and attr(auroParty, "shift-helpbutton1") == nil,
        "every attribute back while paused")
    assert(click:NativeStatus():find("4 custom binding"))
    local plan = click:NativePlan()
    assert(#plan == 4 and plan[1].combo == "ctrl-left" and plan[1].action.spell == "Renew")
    assert(plan[2].combo == "shift-middle" and plan[2].action.macro == "Heal Macro")
    assert(plan[3].reason:find("modifiers") and plan[4].reason:find("pet actions"))
    -- Import and clear refuses to reset while something was left out.
    local ok, message = click:ImportNative(true)
    assert(ok and message:find("Imported 2") and message:find("left in place") and state.resets == 0)
    assert(click:Set("general")["ctrl-left"].spell == "Renew" and click.nativeConflict)
    -- Without the unconvertible ones it resets and AuroClick resumes.
    state.native = { { button = "LeftButton", modifiers = 2, type = 1, actionID = 139 } }
    ok, message = click:ImportNative(true)
    assert(ok and message:find("Kept your AuroClick action") and state.resets == 0, "kept actions block the reset too")
    ok, message = click:ImportNative(true, true)
    assert(ok and state.resets == 1 and message:find("reset"))
    assert(not click.nativeConflict and click:IsRunning() and attr(auroPlayer, "type1") == "target", "resumed")
    assert(attr(auroPlayer, "ctrl-spell1") == "Renew")
    assert(click:Unbind("general", "ctrl-left") and click:Unbind("general", "shift-middle"))
end

-- Per talent group bindings --------------------------------------------------------------------

do
    local shared = click:Set("friendly")["shift-left"]
    assert(engine:SetOption("AuroClick", "perSpec", true))
    assert(click.specKey == "talent:1" and click.db.classes.PRIEST.specs["talent:1"])
    assert(click:Set("friendly")["shift-left"].spell == "Lesser Heal", "a new set starts with the class bindings")
    assert(click:Bind("general", "button4", { type = "spell", spell = "Smite" }))
    assert(attr(auroPlayer, "spell4") == "Smite")
    state.group = 2
    engine.Spec:Refresh()
    assert(click.specKey == "talent:2" and attr(auroPlayer, "spell4") == nil, "the other group's bindings")
    state.group = 1
    engine.Spec:Refresh()
    assert(attr(auroPlayer, "spell4") == "Smite")
    assert(engine:SetOption("AuroClick", "perSpec", false))
    assert(click.specKey == nil and attr(auroPlayer, "spell4") == nil and click:Set("friendly")["shift-left"] == shared,
        "the shared bindings come back unchanged")
end

-- Presets: level-up fill, cleared slots stay cleared ------------------------------------------------

do
    assert(click:Unbind("friendly", "middle"), "the player clears a preset slot")
    book[#book + 1] = { 527, "Dispel Magic" }
    book[#book + 1] = { 2006, "Resurrection" }
    click:ForgetSpells()
    fire("SPELLS_CHANGED")
    assert(click:Set("friendly")["ctrl-right"].spell == "Dispel Magic", "newly learned spells fill unused slots")
    assert(click:Set("hostile")["ctrl-right"].spell == "Dispel Magic")
    assert(click:Set("ooc")["alt-right"].spell == "Resurrection")
    assert(click:Set("friendly")["middle"] == nil, "a slot the player cleared stays cleared")
    local ok, message = click:ApplyPreset(true)
    assert(ok and click:Set("friendly")["middle"].spell == "Power Word: Shield" and message:find("Added 1"),
        "Set up class bindings fills every free slot")
    ok, message = click:ApplyPreset(true)
    assert(ok and message:find("No free"))
end

-- Commands --------------------------------------------------------------------------------------

do
    local command = engine.modules.AuroClick.options.onCommand
    state.output = {}
    command("bind friendly:shift-button5 spell Renew")
    assert(click:Set("friendly")["shift-button5"].spell == "Renew" and said("Bound Shift%-Mouse 5"))
    command("bind anywhere:key-h target")
    assert(click:Set("global")["key-h"].type == "target")
    command("unbind anywhere:key-h")
    assert(click:Set("global")["key-h"] == nil)
    command("unbind friendly:shift-button5")
    assert(click:Set("friendly")["shift-button5"] == nil)
    state.output = {}
    command("bind")
    assert(said("use /auro click bind"))
    command("bindings")
    assert(said("All units:") and said("Left %- Target unit %(default%)"))
    command("exclude CompactRaidFrame1")
    assert(click:IsExcluded(env.CompactRaidFrame1))
    command("include CompactRaidFrame1")
    assert(not click:IsExcluded(env.CompactRaidFrame1))
    state.output = {}
    command("check")
    assert(said("On: true"))
end

-- The editor ------------------------------------------------------------------------------------

do
    click:OpenEditor()
    local editor = click.Editor
    assert(editor.frame and editor.frame:IsShown() and editor.view == "bindings")
    editor.set = "hostile"
    editor:Refresh()
    assert(editor.frame.rows[1]:IsShown())
    -- Record shift-right by clicking the capture button, find a spell, bind.
    state.shift = true
    editor.frame.form.capture.onClick(editor.frame.form.capture, "RightButton")
    state.shift = nil
    assert(editor.combo == "shift-right")
    editor.frame.form.value:SetText("smi")
    editor:RefreshSpells()
    local first = editor.frame.form.spells[1]
    assert(first.spell and first.spell.name == "Smite" and not editor.frame.form.spells[2]:IsShown())
    first.onClick(first)
    assert(click:Set("hostile")["shift-right"].spell == "Smite" and editor.combo == nil, "click a spell to bind it")
    -- A key, recorded.
    editor:RecordKey(true)
    editor.frame.form.key.scripts.OnKeyDown(editor.frame.form.key, "LSHIFT")
    assert(editor.recordingKey, "modifiers alone wait")
    editor.frame.form.key.scripts.OnKeyDown(editor.frame.form.key, "Q")
    assert(editor.combo == "key-q" and not editor.recordingKey)
    editor.kind = "focus"
    editor:BindCurrent()
    assert(click:Set("hostile")["key-q"].type == "focus")
    -- Anywhere takes keys only.
    editor.set = "global"
    editor:SetCombo("left")
    assert(editor.combo == nil)
    -- Removing a default binds Do nothing over it.
    editor.set = "general"
    editor:Refresh()
    local leftRow
    for _, entry in ipairs(editor.frame.rows) do
        if entry:IsShown() and entry.combo.text == "Left" then leftRow = entry end
    end
    assert(leftRow and leftRow.remove.label.text == "Clear")
    leftRow.remove.onClick(leftRow.remove)
    assert(click:Set("general").left.type == "none")
    assert(click:Unbind("general", "left"))
    -- Frames view: exclude a frame from its row.
    editor:Show("frames")
    local playerRow
    for _, entry in ipairs(editor.frame.rows) do
        if entry:IsShown() and entry.combo.text == "PlayerFrame" then playerRow = entry end
    end
    assert(playerRow and playerRow.remove.label.text == "Exclude")
    playerRow.remove.onClick(playerRow.remove)
    assert(click:IsExcluded(env.PlayerFrame))
    click:SetExcluded("PlayerFrame", false)
    -- The pause shows in the editor.
    editor:Show("bindings")
    assert(not editor.frame.banner:IsShown())
    assert(click:Unbind("hostile", "shift-right") and click:Unbind("hostile", "key-q"))
    editor.frame:Hide()
end

-- Profiles and repair ---------------------------------------------------------------------------

do
    assert(engine:CreateProfile("Healer"))
    assert(not click.active, "a new profile has AuroClick off, as AuroUI's other modules")
    assert(attr(auroPlayer, "type1") == nil and attr(auroParty, "shift-helpbutton1") == nil)
    assert(engine:SetModuleEnabled("AuroClick", true))
    assert(click:Set("friendly")["shift-left"].spell == "Lesser Heal", "a new profile starts with the class bindings")
    assert(click:Bind("general", "button4", { type = "spell", spell = "Smite" }))
    assert(engine:SetProfile("Default") and click.active and attr(auroPlayer, "spell4") == nil)
    assert(engine:SetProfile("Healer") and attr(auroPlayer, "spell4") == "Smite")
    assert(engine:SetProfile("Default") and engine:DeleteProfile("Healer"))
    -- Damaged saved data.
    local saved = { perSpec = "yes", tooltip = true, specs = { ["talent:1"] = { sets = { general = { left = 5 } } } },
        excluded = { Frame = true, [3] = true }, editor = {},
        sets = { general = { ["shift-left"] = { type = "spell", spell = "Renew" }, nose = { type = "target" },
            right = { type = "macrotext" } }, global = { left = { type = "target" } }, bogus = {} } }
    local fixed = click:Repair(saved)
    assert(#fixed > 0 and saved.perSpec == false and saved.excluded[3] == nil and saved.excluded.Frame)
    -- Bindings from before they were kept per class move to this class.
    local priest = saved.classes.PRIEST
    assert(saved.sets == nil and saved.specs == nil and priest)
    assert(priest.sets.general["shift-left"] and not priest.sets.general.nose and not priest.sets.general.right)
    assert(next(priest.sets.global) == nil and priest.sets.bogus == nil and priest.sets.ooc)
    assert(next(priest.specs["talent:1"].sets.general) == nil and priest.specs["talent:1"].preset.seen)
    -- One profile, two classes (the Default profile): a paladin's starter
    -- spells saved before move to the paladin, and the priest's slot is free
    -- for its own starter spell again.
    saved = { sets = { friendly = { middle = { type = "spell", spell = "Blessing of Protection" },
        ["shift-left"] = { type = "spell", spell = "Flash Heal" } }, ooc = { ["shift-alt-middle"] =
        { type = "spell", spell = "Blessing of Kings" } } },
        preset = { initialized = true, applied = true, seen = { ["friendly:middle"] = true } } }
    click:Repair(saved)
    priest = saved.classes.PRIEST
    local paladin = saved.classes.PALADIN
    assert(priest.sets.friendly["shift-left"].spell == "Flash Heal" and priest.sets.friendly.middle == nil)
    assert(not priest.preset.seen["friendly:middle"], "the freed slot can take the priest's spell")
    assert(paladin.sets.friendly.middle.spell == "Blessing of Protection"
        and paladin.sets.ooc["shift-alt-middle"].spell == "Blessing of Kings")
    assert(paladin.preset.initialized and paladin.preset.seen["friendly:middle"])
end

-- Off: everything back -------------------------------------------------------------------------------

do
    assert(click:Bind("general", "key-f", { type = "spell", spell = "Renew" }))
    assert(click:Bind("global", "key-g", { type = "spell", spell = "Renew" }))
    assert(click:Bind("combat", "alt-left", { type = "spell", spell = "Renew" }))
    local hover = click:HoverState(auroPlayer)
    assert(engine:SetModuleEnabled("AuroClick", false))
    assert(not click.active and not click:IsRunning())
    assert(attr(auroPlayer, "type1") == nil and attr(auroPlayer, "shift-type1") == nil and attr(auroPlayer, "alt-spell1") == nil)
    assert(attr(env.PlayerFrame, "type1") == "target" and attr(env.PlayerFrame, "*type2") == "togglemenu"
        and attr(env.PlayerFrame, "type2") == nil, "Blizzard's frame exactly as it was")
    assert(hover.owner:GetAttribute("enabled") == false and hover.button:GetAttribute("spell-acf") == nil)
    assert(next(state.overrides) == nil, "Anywhere keys released")
    assert(env.ClickCastHeader:GetAttribute("ac-setup") == "")
    assert(not click.states[auroPlayer].controller:GetAttribute("ac-condition-enabled"))
    runTimers()
end

assert(#state.errors == 0, tostring(state.errors[1]))
print("AuroUI: click casting tests passed")

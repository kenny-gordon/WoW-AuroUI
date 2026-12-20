-- M6: AuroTips. The skin on Blizzard's tooltips (kept through native
-- refreshes, padding, scale, opaque, inset bars, addon tooltips found through
-- the shared backdrop style, embedded tooltips left native), fonts, live
-- restore, settings, repair, profiles and the scan command. Content: class
-- and reaction borders, class names, the target line, Targeted by, guild
-- rank, item levels and inspects, quality borders, ID lines and the health
-- bar, with restricted values.
-- Usage: lua dev/tests/tips.lua
local unpack = table.unpack or unpack
local client = dofile("dev/tests/support/client.lua")

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
local state = { combat = false, errors = {}, output = {}, now = 100, group = {}, inspects = 0, cleared = 0 }
local secret = setmetatable({}, { __tostring = function() return "secret" end })
env.print = function(message) state.output[#state.output + 1] = message end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return state.now end
env.C_Timer = { After = function() end }
-- hooksecurefunc on a method, or on a global function by name.
env.hooksecurefunc = function(object, method, hook)
    if type(object) == "string" then
        object, method, hook = env, object, method
    end
    local original = object[method]
    rawset(object, method, function(...)
        local result = { original(...) }
        hook(...)
        return unpack(result)
    end)
end
env.UIParent = client.widget("Frame", "UIParent")

-- Units: the hovered one is "mouseover"; "<unit>target" follows .target.
local units = {
    player = { name = "Me", class = "MAGE", player = true, guid = "Player-1-00000001", reaction = 5 },
    party1 = { name = "Pal", class = "PRIEST", player = true, guid = "Player-1-00000002", reaction = 5 },
    party2 = { name = "Bud", class = "WARRIOR", player = true, guid = "Player-1-00000003", reaction = 5 },
    boar = { name = "Boar", reaction = 2, guid = "Creature-0-1-2-3-1234-0000000001", health = 30 },
}
local function resolve(unit)
    if units[unit] then return units[unit] end
    local base = type(unit) == "string" and unit:match("^(.+)target$")
    local owner = base and resolve(base)
    if owner and owner.target then return resolve(owner.target) end
end
local function field(key) return function(unit) local u = resolve(unit); return u and u[key] end end
env.UnitExists = function(unit) return resolve(unit) ~= nil end
env.UnitIsUnit = function(a, b)
    if state.secretCompare then return secret end
    local x, y = resolve(a), resolve(b)
    return x ~= nil and x == y
end
env.UnitIsPlayer = function(unit) local u = resolve(unit); return u ~= nil and u.player == true end
env.UnitClass = function(unit) local u = resolve(unit); return u and u.class, u and u.class end
env.UnitName = field("name")
env.UnitGUID = field("guid")
env.UnitReaction = function(unit) return field("reaction")(unit) end
env.UnitHealth = function(unit) return field("health")(unit) or 50 end
env.UnitHealthMax = function() return 100 end
env.UnitHealthMissing = function(unit)
    local value = env.UnitHealth(unit)
    if value == secret then return secret end
    return 100 - value
end
env.IsInRaid = function() return false end
env.IsInGroup = function() return #state.group > 0 end
env.GetNumSubgroupMembers = function() return #state.group end
env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 }, PRIEST = { r = 1, g = 1, b = 1 },
    WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
env.FACTION_BAR_COLORS = { [2] = { r = 1, g = 0, b = 0 }, [5] = { r = 0, g = 1, b = 0 } }
env.GetGuildInfo = function(unit) local u = resolve(unit); if u and u.guild then return u.guild, u.rank end end
-- Items: links and IDs; every gear slot of party1 holds item 200.
local items = {
    [100] = { quality = 4, level = 60, loc = "INVTYPE_CHEST" },
    [101] = { quality = 1, level = 10, loc = "INVTYPE_TABARD" },
    [200] = { quality = 3, level = 100, loc = "INVTYPE_HEAD" },
}
local function item(key)
    if type(key) == "string" then key = tonumber(key:match("item:(%d+)")) end
    return items[key]
end
env.ITEM_QUALITY_COLORS = { [3] = { r = 0, g = 0.44, b = 0.87 }, [4] = { r = 0.64, g = 0.21, b = 0.93 } }
env.C_Item = {
    GetItemQualityByID = function(key) return item(key) and item(key).quality end,
    GetDetailedItemLevelInfo = function(key) return item(key) and item(key).level end,
    GetItemInfoInstant = function(key) local i = item(key); return 0, "", "", i and i.loc end,
}
env.GetInventoryItemLink = function(unit, slot)
    local u = resolve(unit)
    if u and u.gear and slot ~= 4 and slot <= 17 then return "item:200" end
end
env.GetAverageItemLevel = function() return 120, 118 end
env.CanInspect = function() return true end
env.NotifyInspect = function(unit) state.inspects = state.inspects + 1; state.inspected = unit end
env.ClearInspectPlayer = function() state.cleared = state.cleared + 1 end
-- Blizzard's default anchor, the cursor and the modifiers.
state.cursor = { 500, 300 }
env.WorldFrame = client.widget("Frame", "WorldFrame")
env.GameTooltip_SetDefaultAnchor = function(tt, parent)
    tt:SetOwner(parent, "ANCHOR_NONE")
    tt:ClearAllPoints()
    tt:SetPoint("BOTTOMRIGHT", env.UIParent, "BOTTOMRIGHT", -13, 64)
end
env.GetCursorPosition = function() return state.cursor[1], state.cursor[2] end
env.IsShiftKeyDown = function() return state.shift end
-- Tooltip data post-calls, by data type.
local postCalls = {}
env.Enum = { TooltipDataType = { Item = 0, Spell = 1, Unit = 2, UnitAura = 7 } }
env.TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn)
    postCalls[kind] = postCalls[kind] or {}
    table.insert(postCalls[kind], fn)
end }

local created = client.install(env)
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.LibStub = function(name, silent)
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function(value) return value == secret end,
        CanAccessTable = function(t) return t ~= state.lockedData end } }
end
client.methods.SetFormattedText = function(self, format, ...)
    for i = 1, select("#", ...) do
        if select(i, ...) == secret then self.text = "secret:" .. format; return end
    end
    self.text = string.format(format, ...)
end
-- Game events, as the client delivers them to every frame that registered.
local function fire(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end
client.methods.SetAlpha = function(self, value) self.alpha = value end
client.methods.GetAlpha = function(self) return self.alpha or 1 end
client.methods.SetWordWrap = function() end

-- A Blizzard tooltip: NineSlice art, padding, backdrop style.
local function tooltip(name, kind)
    local tt = client.widget(kind or "GameTooltip", name, env.UIParent)
    tt.NineSlice = client.widget("Frame", nil, tt)
    tt.padding = { 0, 0, 0, 0 }
    function tt:SetPadding(a, b, c, d) self.padding = { a, b, c, d } end
    function tt:GetPadding() return unpack(self.padding) end
    function tt:SetBackdropStyle() end
    function tt:SetOwner(owner, anchor) self.owner, self.anchorType = owner, anchor end
    function tt:GetOwner() return self.owner end
    function tt:SetClampedToScreen(value) self.clamped = value end
    function tt:IsClampedToScreen() return self.clamped == true end
    -- Lines, and content built as the client does: cleared, filled, post-calls, shown.
    tt.lines = {}
    function tt:AddLine(text, r, g, b)
        local n = #self.lines + 1
        local line = client.widget("FontString", name and name .. "TextLeft" .. n, self)
        line.text, line.textColor = text, { r or 1, g or 0.82, b or 0 }
        -- The client's lines come with the tooltip's font object.
        line.fontObject = "GameTooltipText"
        self.lines[n] = line
        if name then env[name .. "TextLeft" .. n] = line end
    end
    function tt:NumLines() return #self.lines end
    function tt:ClearLines()
        for n in ipairs(self.lines) do if name then env[name .. "TextLeft" .. n] = nil end end
        self.lines, self.unit, self.item, self.spell = {}, nil, nil, nil
        client.fire(self, "OnTooltipCleared")
    end
    function tt:GetUnit() if self.unit then return env.UnitName(self.unit), self.unit end end
    function tt:GetItem() if self.item then return "Item", "item:" .. self.item, self.item end end
    local function build(self, kind, data)
        for _, fn in ipairs(postCalls[kind] or {}) do fn(self, data) end
        self:Show()
    end
    function tt:SetUnit(unit)
        self:ClearLines()
        self.unit = unit
        self:AddLine(env.UnitName(unit), 1, 1, 1)
        self:AddLine("Level 60")
        build(self, env.Enum.TooltipDataType.Unit, state.lockedData or { guid = env.UnitGUID(unit) })
    end
    function tt:SetItemByID(id, native)
        self:ClearLines()
        self.item = id
        self:AddLine("Item")
        if native then self:AddLine("Item Level " .. native) end
        build(self, env.Enum.TooltipDataType.Item, { id = id })
    end
    function tt:SetSpellByID(id)
        self:ClearLines()
        self:AddLine("Spell")
        build(self, env.Enum.TooltipDataType.Spell, { id = id })
    end
    if name then env[name] = tt end
    return tt
end
local game = tooltip("GameTooltip")
local itemRef = tooltip("ItemRefTooltip")
local ace = tooltip("AceGUITooltip")
env.ITEM_LEVEL = "Item Level %d"
-- Blizzard's health bar under GameTooltip.
local healthBar = client.widget("StatusBar", "GameTooltipStatusBar", game)
env.GameTooltipStatusBar = healthBar
healthBar.barColor, healthBar.height = { 0, 1, 0 }, 8
healthBar:SetPoint("TOPLEFT", game, "BOTTOMLEFT", 2, -1)
healthBar:SetPoint("TOPRIGHT", game, "BOTTOMRIGHT", -2, -1)
env.SharedTooltip_SetBackdropStyle = function() end
env.GameTooltip_ShowStatusBar = function() end
-- The three tooltip font objects, with Blizzard's own font and shadow.
for name, size in pairs({ GameTooltipText = 12, GameTooltipHeaderText = 14, GameTooltipTextSmall = 10 }) do
    local font = client.widget("Font", name)
    font.font = { "Fonts\\FRIZQT__.TTF", size, "" }
    font.shadowOffset = { 1, -1 }
    function font:GetShadowColor() return 0, 0, 0, 1 end
    env[name] = font
end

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
local engine, tips = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
for _, file in ipairs({ "Skin", "Info", "Inspect", "Health", "Anchor", "Core" }) do load("AuroTips/" .. file .. ".lua", "AuroTips", tips) end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
local function set(key, value)
    local ok, failure = engine:SetOption("AuroTips", key, value)
    assert(ok, failure)
end
local function near(a, b) return math.abs(a - b) < 0.001 end
local Skin = engine.Skin

-- Off: Blizzard's tooltips untouched ----------------------------------------------------------------

assert(not engine:IsModuleEnabled("AuroTips"), "off until turned on, as AuroUI's other modules")
assert(not tips:IsSkinned(game) and game.NineSlice.hidden == false)

-- On: the flat skin ---------------------------------------------------------------------------------

assert(engine:SetModuleEnabled("AuroTips", true))
assert(tips.active and tips:IsSkinned(game) and tips:IsSkinned(itemRef))
local selfTest = dofile("dev/tests/support/selftest.lua")
assert(selfTest(engine, "AuroTips") == "pass GameTooltip is styled.", selfTest(engine, "AuroTips"))
assert(game.NineSlice.hidden, "Blizzard's art hidden")
local fill, border = Skin:GetRoles(game)
assert(fill == "window" and border == "border")
assert(engine.Appearance:GetOwner(game) == "AuroTips")
-- The smallest padding where Blizzard asked for less.
assert(game.padding[1] == 8 and game.padding[2] == 8 and game.padding[3] == 8 and game.padding[4] == 6)
-- Blizzard shows its art again on a refresh: it is hidden again.
game.NineSlice:Show()
assert(game.NineSlice.hidden, "kept hidden through Blizzard's own Show")
-- Blizzard asks for more padding (an embedded reward): the larger wins.
game:SetPadding(20, 4, 4, 30)
assert(game.padding[1] == 20 and game.padding[2] == 8 and game.padding[3] == 8 and game.padding[4] == 30)
-- A library's tooltip: styled with addon tooltips on.
assert(tips:IsSkinned(ace))
set("addonTooltips", false)
assert(not tips:IsSkinned(ace) and tips:IsSkinned(game))
set("addonTooltips", true)
assert(tips:IsSkinned(ace))

-- Another addon's tooltip, found through Blizzard's shared style; embedded ones stay native.
local other = tooltip(nil)
env.SharedTooltip_SetBackdropStyle(other, nil, false)
assert(tips:IsSkinned(other) and tips.discovered[other])
local embedded = tooltip(nil)
env.SharedTooltip_SetBackdropStyle(embedded, nil, true)
assert(not tips:IsSkinned(embedded))
local inside = tooltip(nil)
inside.IsEmbedded = true
env.SharedTooltip_SetBackdropStyle(inside, nil, false)
assert(not tips:IsSkinned(inside))
set("addonTooltips", false)
assert(not tips:IsSkinned(other))
local another = tooltip(nil)
env.SharedTooltip_SetBackdropStyle(another, nil, false)
assert(not tips:IsSkinned(another), "addon tooltips off")
set("addonTooltips", true)

-- Scale: Blizzard's tooltips only.
set("scale", 1.2)
assert(near(game.scale, 1.2) and near(itemRef.scale, 1.2) and ace.scale == 1 and other.scale == 1)
-- Opaque.
local fills = {}
local setFillAlpha = Skin.SetFillAlpha
Skin.SetFillAlpha = function(self, frame, alpha)
    fills[frame] = alpha or "palette"
    return setFillAlpha(self, frame, alpha)
end
set("opaque", true)
assert(fills[game] == 1 and fills[itemRef] == 1)
set("opaque", false)
assert(fills[game] == "palette")

-- Gameplay border colors, reset when the tooltip clears.
assert(tips:SetBorderColor(game, 1, 0, 0))
game.scripts.OnTooltipCleared(game)
assert(tips.tooltipState[game].border == nil)

-- An inset progress bar: the bar texture and a flat frame; its art back when off.
local owner = client.widget("Frame", nil, game)
local bar = client.widget("StatusBar", nil, owner)
owner.Bar = bar
local stone = client.widget("Texture", nil, owner)
function owner:GetRegions() return stone end
function bar:GetRegions() return end
local barFill = client.widget("Texture", nil, bar)
barFill.texture = "Interface\\TargetingFrame\\UI-StatusBar"
function bar:GetStatusBarTexture() return barFill end
game.statusBarPool = { EnumerateActive = function() return next, { [owner] = true }, nil end }
env.GameTooltip_ShowStatusBar(game)
assert(stone.alpha == 0 and Skin:GetRoles(bar) == "surface")

-- Fonts: Blizzard's font keeps its face and shadow and takes the sizes.
local text, title, small = env.GameTooltipText, env.GameTooltipHeaderText, env.GameTooltipTextSmall
assert(text.font[1] == "Fonts\\FRIZQT__.TTF" and text.font[2] == 12 and title.font[2] == 14 and small.font[2] == 10)
set("textSize", 13)
set("titleSize", 16)
assert(text.font[2] == 13 and title.font[2] == 16 and text.font[1] == "Fonts\\FRIZQT__.TTF" and text.font[3] == "")
-- Inter outlined, then back to Blizzard's (shadow and all).
set("textStyle", "outline")
assert(text.font[1]:find("Inter", 1, true) and text.font[3] == "OUTLINE")
set("textStyle", "blizzard")
assert(text.font[1] == "Fonts\\FRIZQT__.TTF" and text.font[3] == "" and text.shadowOffset[1] == 1)

-- Commands.
tips.handle.options.onCommand("scan")
assert(state.output[#state.output]:find("styled %d+ tooltips"))
-- find: visible tooltips, styled or not, and what is under the mouse; a
-- forbidden frame (the client's aura buttons and their tooltip) is named so.
do
    local found = {}
    local forbidden = { IsForbidden = function() return true end }
    local shown = game:IsShown()
    game:Show()
    local frames = { game, forbidden }
    env.EnumerateFrames = function(after)
        if after == nil then return frames[1] end
        for i, frame in ipairs(frames) do if frame == after then return frames[i + 1] end end
    end
    env.GetMouseFoci = function() return { forbidden } end
    tips:FindTooltips(function(line) found[#found + 1] = line end, 0)
    assert(found[1]:find("^GameTooltip %(GameTooltip%), styled"), found[1])
    assert(found[2] == "under the mouse: a forbidden frame, in unreadable", found[2])
    assert(found[3] == "GameTooltip: shown, styled.", found[3])
    env.GetMouseFoci = function() return {} end
    env.EnumerateFrames = function() return nil end
    found = {}
    tips:FindTooltips(function(line) found[#found + 1] = line end, 0)
    assert(found[1] == "no tooltip addons can reach is showing." and found[2] == "under the mouse: nothing addons can read.")
    env.EnumerateFrames, env.GetMouseFoci = nil, nil
    if not shown then game:Hide() end
    tips.handle.options.onCommand("find")
    assert(state.output[#state.output]:find("report follows in 3 seconds"))
end

-- Off: Blizzard's look back, live -------------------------------------------------------------------

assert(engine:SetModuleEnabled("AuroTips", false))
assert(not tips:IsSkinned(game) and not game.NineSlice.hidden and game.scale == 1)
assert(game.padding[1] == 20 and game.padding[4] == 30, "Blizzard's latest padding back")
assert(stone.alpha == 1 and bar.barTexture == "Interface\\TargetingFrame\\UI-StatusBar")
assert(text.font[2] == 12 and title.font[2] == 14 and text.font[1] == "Fonts\\FRIZQT__.TTF")
-- Hooks stay but do nothing.
game.NineSlice:Hide()
game.NineSlice:Show()
assert(not game.NineSlice.hidden)
local late = tooltip(nil)
env.SharedTooltip_SetBackdropStyle(late, nil, false)
assert(not tips:IsSkinned(late))
assert(engine:SetModuleEnabled("AuroTips", true))
assert(tips:IsSkinned(game) and game.NineSlice.hidden and near(game.scale, 1.2))

-- Content ------------------------------------------------------------------------------------------

local function lineWith(tt, text)
    for i, line in ipairs(tt.lines) do
        if type(line.text) == "string" and line.text:find(text, 1, true) then return line, i end
    end
end
local function border(tt) return tips.tooltipState[tt].border end
local function color(c, r, g, b) return c and near(c[1], r) and near(c[2], g) and near(c[3], b) end

-- A player: class border and name, guild rank, their own item level.
units.player.guild, units.player.rank = "Guild", "Officer"
game:SetUnit("player")
assert(color(border(game), 0.25, 0.78, 0.92), "class border")
local nameLine = game.lines[1]
assert(color(nameLine.textColor, 0.25, 0.78, 0.92), "class-colored name")
assert(lineWith(game, "Rank:") and lineWith(game, "Officer"))
assert(lineWith(game, "Item level:") and lineWith(game, "|r 118"), "the client's equipped average")
assert(not lineWith(game, "Target") and not lineWith(game, "NPC ID"), "no target; ID lines off by default")
-- Names off: Blizzard's color back, live.
set("classNames", false)
assert(color(nameLine.textColor, 1, 1, 1))
set("classNames", true)
-- A clear restores it too.
game:SetUnit("player")
nameLine = game.lines[1]
game:ClearLines()
assert(color(nameLine.textColor, 1, 1, 1) and border(game) == nil)

-- A creature: reaction border, name untouched, the target line (YOU), the NPC ID.
units.boar.target = "player"
game:SetUnit("boar")
assert(color(border(game), 1, 0, 0) and color(game.lines[1].textColor, 1, 1, 1))
assert(lineWith(game, "Target:") and lineWith(game, "YOU"))
set("showIDs", true)
game:SetUnit("boar")
assert(lineWith(game, "NPC ID: 1234"))
assert(#game.lines == 4, "each line once")
set("showTarget", false)
game:SetUnit("boar")
assert(not lineWith(game, "Target:"))
set("showTarget", true)
-- A restricted data table is treated as missing; the GUID comes from the unit.
state.lockedData = {}
game:SetUnit("boar")
assert(lineWith(game, "NPC ID: 1234"))
state.lockedData = nil

-- Targeted by: group members, followed while the tooltip shows, out of combat only.
state.group = { "party1", "party2" }
units.party1.target = "boar"
game:SetUnit("boar")
local targeted = lineWith(game, "Targeted by (1):")
assert(targeted and targeted.text:find("Pal", 1, true) and not targeted.text:find("Bud", 1, true))
local count = #game.lines
units.party2.target = "boar"
fire("UNIT_TARGET", "party2")
assert(targeted.text:find("(2)", 1, true) and targeted.text:find("Bud", 1, true) and #game.lines == count)
units.party1.target, units.party2.target = nil, nil
fire("UNIT_TARGET", "party1")
assert(targeted.text:find("None", 1, true), "an emptied list says so")
game:SetUnit("boar")
assert(not lineWith(game, "Targeted by"), "nobody: no line")
units.party1.target = "boar"
fire("UNIT_TARGET", "party1")
assert(lineWith(game, "Targeted by (1):"), "added when someone starts")
state.combat = true
game:SetUnit("boar")
assert(not lineWith(game, "Targeted by"), "in combat: left out")
state.combat = false
state.secretCompare = true
game:SetUnit("boar")
assert(not lineWith(game, "Targeted by"), "an unreadable comparison leaves the line out")
state.secretCompare = false
set("targetedBy", false)
game:SetUnit("boar")
assert(not lineWith(game, "Targeted by"))
set("targetedBy", true)
state.group, units.party1.target = {}, nil

-- Other players' item level: one inspect, no faster than the gap, cached.
units.party1.gear = true
game:SetUnit("party1")
assert(state.inspects == 1 and state.inspected == "party1" and not lineWith(game, "Item level:"))
game:SetUnit("party1")
assert(state.inspects == 1, "no second request inside 1.5 seconds")
fire("INSPECT_READY", units.party1.guid)
assert(lineWith(game, "Item level:") and lineWith(game, "|r 100"), "added when the result arrives")
assert(state.cleared == 1)
state.now = 105
game:SetUnit("party1")
assert(state.inspects == 1 and lineWith(game, "|r 100"), "cached")
-- A result for someone no longer shown adds nothing.
units.party2.gear = true
game:SetUnit("party2")
assert(state.inspects == 2)
game:SetUnit("boar")
fire("INSPECT_READY", units.party2.guid)
assert(not lineWith(game, "Item level:"))
-- Never in combat, never with the inspect window open.
tips:ClearInspectCache()
state.now = 200
state.combat = true
game:SetUnit("party1")
assert(state.inspects == 2)
state.combat = false
env.InspectFrame = client.widget("Frame", "InspectFrame")
game:SetUnit("party1")
assert(state.inspects == 2)
env.InspectFrame = nil
set("showItemLevel", false)
game:SetUnit("party1")
assert(state.inspects == 2 and not lineWith(game, "Item level:"))
set("showItemLevel", true)

-- Items: quality borders (common stays neutral), item level on gear, IDs.
game:SetItemByID(100)
assert(color(border(game), 0.64, 0.21, 0.93) and lineWith(game, "Item level:") and lineWith(game, "Item ID: 100"))
game:SetItemByID(101)
assert(border(game) == nil and not lineWith(game, "Item level:"), "common, and a tabard has no level")
game:SetItemByID(200, 100)
assert(not lineWith(game, "Item level:"), "the client printed one already")
set("itemBorder", false)
game:SetItemByID(100)
assert(border(game) == nil)
set("itemBorder", true)
-- Spells and auras.
game:SetSpellByID(133)
assert(lineWith(game, "Spell ID: 133"))
tips.handle.options.onCommand("ids")
assert(tips.db.showIDs == false and state.output[#state.output]:find("ID lines off", 1, true))
game:SetSpellByID(133)
assert(not lineWith(game, "Spell ID"))

-- The health bar: flush under the tooltip, unit color, value text.
local health = tips.healthState()
game:SetUnit("boar")
assert(healthBar.points[1][2] == game and healthBar.points[1][3] == "BOTTOMLEFT", "flush layout")
assert(Skin:GetRoles(health.frame) == "window")
assert(color(healthBar.barColor, 1, 0, 0), "reaction color")
assert(health.text.text == "")
-- Blizzard recolors on a unit change: the unit color goes on again.
healthBar:SetStatusBarColor(0, 0.9, 0)
assert(color(healthBar.barColor, 1, 0, 0) and color(health.color, 0, 0.9, 0))
set("healthFormat", "current")
game:SetUnit("boar")
assert(health.text.text == "30" and healthBar.height == 12)
-- Restricted health still shows, as on the unit frames.
units.boar.health = secret
game:SetUnit("boar")
assert(health.text.text == "secret:%d")
units.boar.health = 30
set("healthBarColor", "blizzard")
assert(color(healthBar.barColor, 0, 0.9, 0))
set("healthBarColor", "unit")
set("showHealthBar", false)
assert(healthBar.alpha == 0)
set("showHealthBar", true)
assert(healthBar.alpha == 1)

-- Off: lines, colors and the bar back to Blizzard's.
game:SetUnit("player")
nameLine = game.lines[1]
assert(engine:SetModuleEnabled("AuroTips", false))
assert(color(nameLine.textColor, 1, 1, 1))
assert(healthBar.points[1][3] == "BOTTOMLEFT" and healthBar.points[1][4] == 2 and color(healthBar.barColor, 0, 0.9, 0))
assert(healthBar.height == 8 and health.text.text == "")
game:SetUnit("player")
assert(not lineWith(game, "Rank:") and color(game.lines[1].textColor, 1, 1, 1), "inert while off")
assert(engine:SetModuleEnabled("AuroTips", true))
game:SetUnit("player")
assert(lineWith(game, "Rank:"))

-- Placement ----------------------------------------------------------------------------------------

local function point(frame) return frame.points[1] end
-- Blizzard's default: untouched.
env.GameTooltip_SetDefaultAnchor(game, env.UIParent)
assert(point(game)[1] == "BOTTOMRIGHT" and point(game)[4] == -13 and not tips:IsPlaced())
-- At the cursor for world units: Blizzard's cursor anchor; unit frames keep Blizzard's.
set("anchor", "cursorWorld")
env.GameTooltip_SetDefaultAnchor(game, env.UIParent)
assert(game.anchorType == "ANCHOR_CURSOR")
local unitFrame = client.widget("Button", nil, env.UIParent)
env.GameTooltip_SetDefaultAnchor(game, unitFrame)
assert(game.anchorType == "ANCHOR_NONE" and point(game)[4] == -13)
-- A side of the cursor, followed while it moves.
set("anchor", "cursor")
set("cursorDirection", "right")
env.GameTooltip_SetDefaultAnchor(game, unitFrame)
assert(tips:IsPlaced() and point(game)[1] == "LEFT" and point(game)[3] == "BOTTOMLEFT")
assert(near(point(game)[4], 524 / 1.2) and near(point(game)[5], 300 / 1.2), "distance in UI units, at the tooltip's scale")
assert(game.clamped == true)
state.cursor = { 600, 300 }
game.scripts.OnUpdate(game)
assert(near(point(game)[4], 624 / 1.2))
-- Back to Blizzard's: Blizzard's point and clamping return.
set("anchor", "default")
assert(not tips:IsPlaced() and point(game)[1] == "BOTTOMRIGHT" and point(game)[4] == -13 and game.clamped == false)
-- The fixed position: a layout mover.
assert(not engine.Layout:GetEntry("AuroTips:anchor").spec.isActive())
set("anchor", "screen")
local anchor = env.AuroTipsAnchor
assert(anchor and not anchor.hidden and point(anchor)[1] == "BOTTOMRIGHT" and point(anchor)[4] == -100)
assert(engine.Layout:GetEntry("AuroTips:anchor").spec.isActive())
env.GameTooltip_SetDefaultAnchor(game, unitFrame)
assert(point(game)[1] == "BOTTOMRIGHT" and point(game)[2] == anchor and point(game)[4] == 0)
assert(engine.Layout:SetUnlocked(true))
assert(engine.Layout:SetOffset(engine.Layout:GetEntry("AuroTips:anchor"), "x", 40))
assert(engine.Layout:SetUnlocked(false))
assert(tips.db.anchorPosition.x == 40 and point(anchor)[4] == 40)
assert(engine.Layout:Reset("AuroTips") and tips.db.anchorPosition.x == -100 and point(anchor)[4] == -100)
-- Blizzard Classic and Modern: the corner of Blizzard's tooltip spot; Aurochs brings back its own.
for _, name in ipairs({ "classic", "modern" }) do
    assert(engine.Layout:ApplyLayout(name))
    assert(tips.db.anchorPosition.x == -9 and tips.db.anchorPosition.y == 85 and point(anchor)[4] == -9)
end
assert(engine.Layout:ApplyLayout("aurochs") and tips.db.anchorPosition.x == -100 and point(anchor)[4] == -100)
-- Another addon's anchor stays theirs.
game:SetOwner(unitFrame, "ANCHOR_TOP")
assert(not tips:IsPlaced())
set("anchor", "default")
assert(anchor.hidden)

-- Combat: hiding, with a modifier to show.
set("combatHide", "world")
state.combat = true
local function hover(owner, unit)
    game:Hide()
    env.GameTooltip_SetDefaultAnchor(game, owner)
    game:SetUnit(unit)
    return not game.hidden
end
assert(not hover(env.UIParent, "boar"), "world units hidden")
assert(hover(unitFrame, "boar"), "unit frames shown")
state.shift = true
assert(hover(env.UIParent, "boar"), "Shift shows it")
state.shift = secret
assert(not hover(env.UIParent, "boar"), "a restricted modifier never shows it")
state.shift = false
-- Moving from one unit to another without a new OnShow.
state.combat = false
assert(hover(env.UIParent, "boar"))
state.combat = true
game:SetUnit("player")
assert(game.hidden)
set("combatHide", "units")
assert(not hover(unitFrame, "boar"))
game:Hide()
game:SetItemByID(100)
assert(not game.hidden, "items show")
set("combatHide", "all")
game:Hide()
game:SetItemByID(100)
assert(game.hidden)
set("combatModifier", "none")
state.shift = true
assert(not hover(unitFrame, "boar"))
state.combat, state.shift = false, false
assert(hover(env.UIParent, "boar"), "out of combat")
set("combatModifier", "shift")
set("combatHide", "never")
-- Off while placed: Blizzard's anchor back; the hooks do nothing.
set("anchor", "cursor")
env.GameTooltip_SetDefaultAnchor(game, unitFrame)
assert(tips:IsPlaced())
assert(engine:SetModuleEnabled("AuroTips", false))
assert(not tips:IsPlaced() and point(game)[1] == "BOTTOMRIGHT" and point(game)[4] == -13)
env.GameTooltip_SetDefaultAnchor(game, unitFrame)
assert(not tips:IsPlaced() and point(game)[4] == -13)
assert(engine:SetModuleEnabled("AuroTips", true))
set("anchor", "default")

-- Repair and profiles ------------------------------------------------------------------------------

local saved = tips.db
saved.textSize, saved.scale, saved.textStyle, saved.opaque = 99, 7, "comic", "yes"
saved.healthFormat, saved.healthBarColor, saved.healthBarHeight, saved.showIDs = "custom", "pink", 0, 1
saved.anchor, saved.cursorDistance, saved.anchorPosition = "moon", 500, { x = "left" }
local fixed = tips:Repair(saved)
assert(saved.textSize == 12 and saved.scale == 1 and saved.textStyle == "blizzard" and saved.opaque == false)
assert(saved.healthFormat == "none" and saved.healthBarColor == "unit" and saved.healthBarHeight == 12)
assert(saved.showIDs == false and saved.anchor == "default" and saved.cursorDistance == 24)
assert(saved.anchorPosition.point == "BOTTOMRIGHT" and saved.anchorPosition.x == -100)
assert(#fixed == 11)

assert(#state.errors == 0, tostring(state.errors[1]))
print("AuroTips: the skin on Blizzard's tooltips, native refreshes, padding, addon and embedded tooltips, scale, "
    .. "borders, inset bars, fonts, live restore, inert hooks, class and reaction borders, class names, the target "
    .. "line, Targeted by, guild rank, item levels and inspects, quality borders, ID lines, the health bar, "
    .. "restricted values, cursor and fixed placement, the layout mover, combat hiding with a modifier, commands and "
    .. "repair passed")

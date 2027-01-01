-- M5d: the engine's client-drawn aura buttons (AuroEngine.Auras).
-- Part 1, AuroFrames' player buff and debuff boxes: containers, buttons
-- painted once, right-click cancel, debuff type borders, weapon enchants,
-- sorting and growth, frame types through the Cleaner (Blizzard's buff frame
-- silenced and given back), clients that refuse containers, the layout
-- editor, repair, combat deferral and turning the module off.
-- Part 2, the unit frame aura rows (UnitFrameAuras.lua): rows under the
-- detail row, filters, one container per filter set, settings, the debuff
-- type border, and the frames below making room unless moved by hand.
-- Usage: lua dev/tests/auras.lua
local client = dofile("dev/tests/support/client.lua")

-- A Forever-like client. options.containers = false: no AuraContainer
-- enums; options.refuse = true: the client refuses aura groups.
local function newClient(options)
    options = options or {}
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.SlashCmdList = {}
    env.IsLoggedIn = function() return false end
    env.print = function() end
    local state = { combat = false, errors = {}, now = 100 }
    env.InCombatLockdown = function() return state.combat end
    env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
    env.GetTime = function() return state.now end
    env.C_Timer = { After = function() end }
    env.UIParent = client.widget("Frame", "UIParent")
    env.UIParent.width, env.UIParent.height = 1000, 600
    client.install(env)
    local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
    env.LibStub = function(name, silent)
        if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
        return { Secret = { IsSecret = function() return false end } }
    end
    client.methods.SetAlpha = function(self, value) self.alpha = value end
    client.methods.SetWordWrap = function() end
    env.UnitExists = function() return true end
    env.UnitHealth, env.UnitHealthMax = function() return 100 end, function() return 100 end
    env.UnitHealthMissing = function() return 0 end
    env.UnitPower, env.UnitPowerMax = function() return 20 end, function() return 50 end
    env.UnitPowerType = function() return 0, "MANA" end
    env.UnitName = function(unit) return unit end
    env.GetUnitName = env.UnitName
    env.UnitIsUnit = function(a, b) return a == b end
    env.UnitIsPlayer = function(unit) return unit == "player" end
    env.UnitClass = function() return "Mage", "MAGE" end
    env.UnitReaction = function() return 2 end
    env.UnitIsConnected = function() return true end
    for _, query in ipairs({ "UnitIsTapDenied", "UnitIsGhost", "UnitIsFeignDeath", "UnitIsDeadOrGhost",
        "UnitIsAFK", "UnitIsDND" }) do
        env[query] = function() return false end
    end
    env.RAID_CLASS_COLORS = { MAGE = { r = 0.1, g = 0.2, b = 0.9 } }
    env.FACTION_BAR_COLORS = { [2] = { r = 0.9, g = 0.1, b = 0.2 } }
    env.PowerBarColor = { MANA = { r = 0, g = 0, b = 1 } }
    env.UnitCastingInfo, env.UnitChannelInfo = function() end, function() end
    env.RegisterUnitWatch = function(frame) frame:Show() end
    env.UnregisterUnitWatch = function() end
    env.RegisterAttributeDriver, env.UnregisterAttributeDriver = function() end, function() end
    env.CreateColor = function(r, g, b, a) return { r, g, b, a } end

    -- Blizzard's frames; the buff frame listens for UNIT_AURA.
    for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "BuffFrame", "DebuffFrame" }) do
        env[name] = client.widget("Frame", name, env.UIParent)
    end
    env.BuffFrame:RegisterEvent("UNIT_AURA")

    -- The client's aura container.
    state.containers = {}
    local createFrame = env.CreateFrame
    env.CreateFrame = function(kind, name, parent, template)
        local frame = createFrame(kind, name, parent, template)
        if kind ~= "AuraContainer" then return frame end
        frame.groups, frame.enchants, frame.layouts = {}, {}, {}
        function frame:SetUnit(unit) self.auraUnit = unit end
        function frame:UpdateAllAuras() self.refreshed = (self.refreshed or 0) + 1 end
        function frame:AddAuraGroup(key, filter, opts)
            if options.refuse then error("aura groups are not allowed") end
            if opts.candidateFilters and state.refuseFilters then error("candidateFilters: unknown option") end
            self.groups[key] = { filter = filter, opts = opts }
        end
        function frame:AddItemEnchantment(slot, opts) self.enchants[#self.enchants + 1] = { slot = slot, opts = opts } end
        function frame:SetFlowLayoutAnchorPoint(point) self.flowAnchor = point end
        function frame:SetFlowLayoutGrowthDirection(a, b) self.growth = { a, b } end
        function frame:SetFlowLayoutMaximumLineSize(size) self.lineSize = size end
        function frame:SetAuraGroupLayout(key, layout) self.layouts[key] = layout end
        function frame:SetAuraGroupSortMethod(key, method, direction) self.sort = { key, method, direction } end
        function frame:SetItemEnchantmentLayout(layout) self.enchantLayout = layout end
        state.containers[#state.containers + 1] = frame
        return frame
    end
    if options.containers ~= false then
        env.AuraContainerSortMethod = { Expiration = "expiration", Name = "name", AuraInstanceIDOnly = "id" }
        env.AuraContainerSortDirection = { Normal = "normal", Reverse = "reverse" }
        env.AuraContainerItemEnchantmentSlot = { MainHand = 16, OffHand = 17 }
        env.AnchorUtil = { FlowDirection = { Left = "left", Right = "right", Down = "down" } }
        env.Enum = { CustomAuraButtonDispelTypeTextureStyle = { PreserveAsset = 1 } }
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
    local engine, frames = {}, {}
    for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
        load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
    end
    for _, file in ipairs({ "Frame", "Cast", "PlayerAuras", "ClassResources", "Groups", "Bosses", "FlagCarriers", "RaidTools", "Fader", "Core" }) do
        load("AuroFrames/" .. file .. ".lua", "AuroFrames", frames)
    end
    engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
    engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
    return env, state, engine, frames
end

-- The client creating a button in a container's group (or weapon slot).
local function spawn(container, key, slot)
    local button = client.widget("Button")
    button.registered = {}
    function button:SetIcon(region) self.registered.icon = region end
    function button:SetApplicationCount(region) self.registered.count = region end
    function button:SetDurationText(region) self.registered.time = region end
    function button:SetDurationCooldown(cooldown) self.registered.sweep = cooldown end
    function button:SetCancelAuraButtons(which) self.cancel = which end
    function button:SetTooltipAnchorPoint(point) self.tooltip = point end
    function button:AddPandemicRegion(region)
        self.pandemic = self.pandemic or {}
        self.pandemic[#self.pandemic + 1] = region
    end
    function button:AddDispelTypeTexture(texture, info)
        self.dispel = self.dispel or {}
        self.dispel[#self.dispel + 1] = { texture, info }
    end
    local opts = slot and container.enchants[slot].opts or container.groups[key].opts
    opts.initializeFrame(button)
    return button
end

local function near(a, b) return math.abs(a - b) < 0.001 end

-- The player boxes' containers, among every container made.
local function boxes(state)
    local count = 0
    for _, container in ipairs(state.containers) do
        if container.name and container.name:lower():find("^auroframes.*buffscontainer$") then count = count + 1 end
    end
    return count
end

local env, state, engine, frames = newClient()
local hidden = engine.Cleaner.hiddenParent
local function set(key, value)
    local ok, failure = engine:SetOption("AuroFrames", key, value)
    assert(ok, failure)
end
local function profile() return env.AuroEngineDB.namespaces.AuroFrames.profiles.Default end
local function afterCombat()
    state.combat = false
    engine.events.scripts.OnEvent(engine.events, "PLAYER_REGEN_ENABLED")
end

-- Nothing is built while AuroFrames is off.
assert(not env.AuroFramesBuffs and #state.containers == 0, "nothing while AuroFrames is off")
assert(engine:SetModuleEnabled("AuroFrames", true))

-- Two boxes left of the minimap, buffs above debuffs; Blizzard's frames
-- parked with their aura events silenced.
local buffs, debuffs = env.AuroFramesBuffs, env.AuroFramesDebuffs
assert(buffs and debuffs and not buffs.hidden and not debuffs.hidden)
assert(buffs.width == 222 and buffs.height == 94)
assert(buffs.points[1][1] == "TOPRIGHT" and buffs.points[1][3] == "TOPRIGHT" and buffs.points[1][4] == -214
    and buffs.points[1][5] == -4 and debuffs.points[1][5] == -103)
local buffBox, debuffBox = buffs.container, debuffs.container
-- Three rows of buffs end above the debuffs' top row.
local rows = buffBox.layouts.buffs
assert(3 * rows.elementHeight + 2 * rows.lineSpacing == buffs.height
    and buffs.points[1][5] - buffs.height > debuffs.points[1][5], "three rows fit in each box")
-- More buffs than fit: the debuffs step down whole rows, wait in combat, and come back.
local buffCount, unreadable, enchanted = 21, false, false
env.C_UnitAuras = { GetAuraDataByIndex = function(unit, index, filter)
    if unreadable then error("auras are secret") end
    assert(unit == "player" and filter == "HELPFUL")
    return index <= buffCount and {} or nil
end }
local function countBuffs(count, event)
    buffCount = count
    frames.playerAurasWatcher.scripts.OnEvent(frames.playerAurasWatcher, event or "UNIT_AURA", "player")
    return debuffs.points[#debuffs.points][5]
end
assert(countBuffs(21) == -103, "three rows: where they were")
assert(countBuffs(22) == -103 - 29, "a fourth row fits with a gap")
assert(countBuffs(29) == -103 - 61 and countBuffs(28) == -103 - 29)
unreadable = true
assert(countBuffs(3) == -103 - 29, "hidden auras: left alone")
unreadable, state.combat = false, true
assert(countBuffs(3) == -103 - 29, "not in combat")
state.combat = false
assert(countBuffs(3, "PLAYER_REGEN_ENABLED") == -103, "back after the fight")
env.C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function(slot)
    if enchanted and slot == 16 then return {} end
end }
enchanted = true
assert(countBuffs(21) == -103 - 29, "a weapon enchant takes a place too")
enchanted = false
assert(countBuffs(21) == -103 and profile().positions.debuffs.y == -103, "the saved position is never changed")
-- The box shows 40 buffs at most: a 41st needs no row.
buffCount = 40
set("playerAuras.perRow", 8)
local full = debuffs.points[#debuffs.points][5]
assert(full < -103 and countBuffs(41) == full, "hidden buffs move nothing")
-- Six icons a row are taller, so the third row needs the step.
buffCount = 13
set("playerAuras.perRow", 6)
assert(debuffs.points[#debuffs.points][5] == -103 - 12)
set("playerAuras.perRow", 7)
assert(debuffs.points[#debuffs.points][5] == -103)
-- Debuffs moved elsewhere are left alone.
local spot = profile().positions.debuffs
local x = spot.x
profile().playerAuras.followMinimap, spot.x = false, -600
assert(countBuffs(40) == -103)
profile().playerAuras.followMinimap, spot.x = true, x
buffCount = 0
env.C_UnitAuras = nil
assert(buffBox.auraUnit == "player" and buffBox.groups.buffs.filter == "HELPFUL"
    and buffBox.groups.buffs.opts.maxFrameCount == 40)
assert(debuffBox.groups.debuffs.filter == "HARMFUL" and #debuffBox.enchants == 0)
assert(#buffBox.enchants == 2 and buffBox.enchants[1].slot == 16 and buffBox.enchants[2].slot == 17)
assert(buffBox.flowAnchor == "TOPRIGHT" and buffBox.growth[1] == "left" and buffBox.growth[2] == "down")
assert(buffBox.lineSize == 222 and buffBox.layouts.buffs.elementWidth == 30 and buffBox.layouts.buffs.elementSpacing == 2)
assert(buffBox.enchantLayout.elementWidth == 30 and not debuffBox.enchantLayout)
assert(buffBox.sort[2] == "expiration" and buffBox.sort[3] == "reverse", "longest first")
assert(env.BuffFrame:GetParent() == hidden and env.DebuffFrame:GetParent() == hidden)
assert(env.BuffFrame.events.UNIT_AURA == nil, "the hidden buff frame does not run its own updates")

-- A buff: painted once, its regions registered, right-click cancels.
local buff = spawn(buffBox, "buffs")
assert(buff.cancel == "RightButtonUp" and buff.tooltip == "ANCHOR_BOTTOMLEFT")
assert(buff.width == 30 and buff.registered.icon == buff.auro.icon and buff.registered.count == buff.auro.count
    and buff.registered.time == buff.auro.time)
assert(not buff.dispel and not buff.auro.timeLayer.hidden)
local border = engine.Skin:GetColors("AuroFrames").border
assert(near(buff.auro.edges[1].colorTexture[1], border[1]) and buff.auro.icon.texCoord[1] > 0)
assert(buff.auro.time.font[3] == "OUTLINE" and buff.auro.time.font[2] == 12)
-- A debuff: no cancel; its border shows the debuff type, red when untyped.
local debuff = spawn(debuffBox, "debuffs")
assert(not debuff.cancel and #debuff.dispel == 4 and debuff.dispel[1][1] == debuff.auro.edges[1])
local map = debuff.dispel[1][2].customDispelColorMap
assert(near(map.None[1], 0.8) and debuff.dispel[1][2].showWithoutDispelType == true)
assert(debuff.auro.edges[1].colorTexture[1] == 1, "white, for the client to tint")
-- A weapon enchant: purple border, cancellable.
local weapon = spawn(buffBox, nil, 1)
assert(near(weapon.auro.edges[1].colorTexture[1], 0.6) and weapon.cancel == "RightButtonUp" and not weapon.dispel)

-- Leftover icons: every aura is read again after a druid changes form, in
-- combat too, and when a fight ends. Other classes' stances read nothing.
do
    local watcher, timers, class = engine.Auras.watcher, {}, env.UnitClass
    local after = env.C_Timer.After
    env.C_Timer.After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end
    local function fire(event) watcher.scripts.OnEvent(watcher, event) end
    fire("UPDATE_SHAPESHIFT_FORM")
    assert(#timers == 0 and not buffBox.refreshed, "a mage's stance changes nothing")
    env.UnitClass = function() return "Druid", "DRUID" end
    state.combat = true
    fire("UPDATE_SHAPESHIFT_FORM")
    assert(#timers == 2 and not buffBox.refreshed)
    for _, timer in ipairs(timers) do timer.fn() end
    assert(buffBox.refreshed == 2 and debuffBox.refreshed == 2)
    state.combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(buffBox.refreshed == 3)
    -- A client that refuses raises no error.
    local update = buffBox.UpdateAllAuras
    buffBox.UpdateAllAuras = function() error("restricted") end
    fire("PLAYER_REGEN_ENABLED")
    assert(debuffBox.refreshed == 4 and #state.errors == 0, "one refusal does not stop the rest")
    buffBox.UpdateAllAuras = update
    env.UnitClass, env.C_Timer.After = class, after
end

-- Settings: icons per row, time text, sort, growth, size.
set("playerAuras.perRow", 6)
assert(buffBox.layouts.buffs.elementWidth == 35 and buff.width == 35 and debuff.width == 35)
set("playerAuras.showTime", false)
assert(buff.auro.timeLayer.hidden and buff.registered.time == buff.auro.time, "the timer binding stays")
assert(spawn(buffBox, "buffs").auro.timeLayer.hidden, "new buttons follow")
set("playerAuras.showTime", true)
set("playerAuras.sort", "name")
assert(buffBox.sort[2] == "name" and buffBox.sort[3] == "normal")
set("playerAuras.sort", "index")
assert(buffBox.sort[2] == "id")
set("playerAuras.growth", "right")
assert(buffBox.flowAnchor == "TOPLEFT" and buffBox.growth[1] == "right" and buffBox.points[1][1] == "TOPLEFT")
set("playerAuras.width", 300)
set("playerAuras.height", 80)
assert(buffs.width == 300 and buffs.height == 80 and buffBox.lineSize == 300)
-- A button the client made forbidden is left alone.
local before = debuff.width
debuff.IsForbidden = function() return true end
set("playerAuras.perRow", 8)
assert(debuff.width == before and buff.width == 35)
assert(#state.errors == 0, tostring(state.errors[1]))

-- Frame types: Blizzard's buff frame back working, both, none.
set("playerAuras.display", "blizzard")
assert(buffs.hidden and debuffs.hidden and buffBox.hidden)
assert(env.BuffFrame:GetParent() == env.UIParent and env.BuffFrame.events.UNIT_AURA == true,
    "Blizzard's buff frame comes back with its events")
assert(engine:SetOption("AuroFrames", "playerAuras.perRow", 7) == nil, "the size waits for AuroUI's boxes")
set("playerAuras.display", "both")
assert(not buffs.hidden and env.BuffFrame:GetParent() == env.UIParent)
set("playerAuras.display", "hidden")
assert(buffs.hidden and env.BuffFrame:GetParent() == hidden)
set("playerAuras.display", "auro")
assert(not buffs.hidden and not buffBox.hidden and env.BuffFrame:GetParent() == hidden)
assert(boxes(state) == 2, "the containers are reused")

-- The layout editor moves and resets them.
local entry = engine.Layout:GetEntry("AuroFrames:buffs")
assert(entry and engine.Layout:GetEntry("AuroFrames:debuffs"))
assert(engine.Layout:SetUnlocked(true))
engine.Layout:Nudge(entry, -10, 0)
assert(profile().positions.buffs.x == -224 and buffs.points[1][4] == -224)
assert(engine.Layout:SetUnlocked(false))
assert(engine.Layout:Reset("AuroFrames"))
assert(profile().positions.buffs.x == -214 and buffs.points[1][4] == -214)
assert(profile().playerAuras.followMinimap == true, "a reset follows the map again")

-- M9: at their default spot the boxes keep their gap left of AuroMaps' map.
assert(engine.Layout:Publish("AuroMaps", "minimapLeft", 800))
assert(profile().positions.buffs.x == 800 - 1000 - 12 and buffs.points[1][4] == -212, "follows the map")
assert(profile().positions.debuffs.x == -212 and debuffs.points[1][4] == -212)
assert(engine.Layout:SetUnlocked(true))
engine.Layout:Nudge(entry, -10, 0)
assert(engine.Layout:SetUnlocked(false))
assert(profile().playerAuras.followMinimap == false, "a sideways move stops following")
assert(engine.Layout:Publish("AuroMaps", "minimapLeft", 700))
assert(profile().positions.buffs.x == -222, "moved boxes stay put")
assert(engine.Layout:Reset("AuroFrames"))
assert(profile().playerAuras.followMinimap and profile().positions.buffs.x == 700 - 1000 - 12)
assert(engine.Layout:Publish("AuroMaps", "minimapLeft", nil))
assert(profile().positions.buffs.x == -214 and buffs.points[1][4] == -214, "back to the default without AuroMaps")

-- Blizzard Classic and Modern use the same spot and follow the map as Aurochs does.
assert(engine.Layout:Publish("AuroMaps", "minimapLeft", 800))
assert(engine.Layout:ApplyLayout("classic"))
assert(profile().positions.buffs.x == 800 - 1000 - 12 and profile().positions.buffs.y == -4)
assert(buffs.points[1][4] == -212)
assert(profile().positions.debuffs.x == -212 and debuffs.points[1][5] == -103)
assert(engine.Layout:SetUnlocked(true))
engine.Layout:Nudge(entry, -10, 0)
assert(engine.Layout:SetUnlocked(false))
assert(profile().playerAuras.followMinimap == false and profile().positions.buffs.x == -222, "moves stay put")
assert(engine.Layout:ApplyLayout("aurochs"))
assert(profile().positions.buffs.x == 800 - 1000 - 12 and buffs.points[1][4] == -212, "Aurochs follows again")
assert(engine.Layout:Publish("AuroMaps", "minimapLeft", nil))

-- Damaged settings go back to their defaults.
local saved = profile().playerAuras
saved.perRow, saved.sort, saved.display, saved.showTime = 99, "random", "huge", "yes"
profile().positions.debuffs = { x = "left" }
local fixed = frames:Repair(profile())
table.sort(fixed)
assert(table.concat(fixed, ",") == "debuffs.position,playerAuras.display,playerAuras.perRow,playerAuras.showTime,"
    .. "playerAuras.sort", table.concat(fixed, ","))
assert(saved.perRow == 7 and saved.display == "auro" and saved.sort == "time" and saved.showTime == true)

-- In combat a change waits; Blizzard's frame comes back after it.
state.combat = true
set("playerAuras.display", "blizzard")
assert(not buffs.hidden and env.BuffFrame:GetParent() == hidden)
afterCombat()
assert(buffs.hidden and env.BuffFrame:GetParent() == env.UIParent)
set("playerAuras.display", "auro")

-- Turning AuroFrames off gives Blizzard's frames back working.
assert(engine:SetModuleEnabled("AuroFrames", false))
assert(buffs.hidden and debuffs.hidden and env.BuffFrame:GetParent() == env.UIParent
    and env.DebuffFrame:GetParent() == env.UIParent and env.BuffFrame.events.UNIT_AURA == true)
assert(engine:SetModuleEnabled("AuroFrames", true))
assert(not buffs.hidden and env.BuffFrame:GetParent() == hidden and boxes(state) == 2)
assert(#state.errors == 0, tostring(state.errors[1]))

-- Part 2: frame aura rows -------------------------------------------------------------------

local UnitFrame = engine.UnitFrame
local player, target, focus, pet = env.AuroFramesPlayer, env.AuroFramesTarget, env.AuroFramesFocus, env.AuroFramesPet
local function units() return profile().units end
local function positions() return profile().positions end

-- From the frame's left edge; an empty detail row takes no room, a filled
-- one (player text 11: 10 + 3) pushes the row under it.
local row = player.auraRow
-- Below the iron rim when one shows (the Aurochs default).
local rim = engine.Theme:EdgeRoom(player)
assert(rim > 0 and engine.Theme:EdgeRoom(pet) > 0, "rimmed frames")
assert(row and not row.hidden and row.points[1][1] == "TOPLEFT" and row.points[1][2] == player
    and row.points[1][3] == "BOTTOMLEFT" and row.points[1][5] == -1 - rim, "no gap under an empty detail row")
env.UnitIsGroupLeader = function(unit) return unit == "player" end
UnitFrame:UpdateDetails(player)
assert(player.detailText.text == "Leader" and row.points[1][5] == -14 - rim)
-- 260 wide, 18 icons and a gap of 1: 13 a row, so 3 + 3 fit one row.
assert(row.width == 246 and row.height == 19 and UnitFrame:AuraRoom(units().player, profile()) == 19)
local box = player.auro.auraContainer
assert(box.auroUnit == "player" and box.groups.buffs.filter == "HELPFUL" and box.groups.buffs.opts.maxFrameCount == 3
    and box.groups.debuffs.filter == "HARMFUL" and box.groups.debuffs.opts.maxFrameCount == 3)
assert(box.flowAnchor == "TOPLEFT" and box.growth[1] == "right" and box.lineSize == 246
    and box.layouts.buffs.elementWidth == 18 and box.layouts.debuffs.elementSpacing == 1)
-- The default counts: the target 8 buffs and only your 12 debuffs (10 a row:
-- two rows), the focus 8 and 12 (7 a row: three), the small frames 3 and 3 at 12.
local targetBox = target.auro.auraContainer
assert(targetBox.groups.buffs.opts.maxFrameCount == 8 and targetBox.groups.debuffs.filter == "HARMFUL|PLAYER"
    and targetBox.groups.debuffs.opts.maxFrameCount == 12 and target.auraRow.height == 38)
assert(focus.auraRow.height == 57 and focus.auro.auraContainer.groups.debuffs.filter == "HARMFUL")
assert(pet.auraRow.height == 13 and pet.auro.auraContainer.layouts.buffs.elementWidth == 12)
assert(pet.auraRow.points[1][5] == -1 - rim, "no detail row on the pet")
-- The row moves back up when the detail row empties again.
env.UnitIsGroupLeader = function() return false end
UnitFrame:UpdateDetails(player)
assert(player.detailText.text == "" and row.points[1][5] == -1 - rim)
env.UnitIsGroupLeader = function(unit) return unit == "player" end
UnitFrame:UpdateDetails(player)
assert(row.points[1][5] == -14 - rim)

-- Aura rows hang into the room the layout leaves: no frame moves for them.
assert(positions().focus.y == 250 and positions().focustarget.y == 257)
assert(positions().pet.y == 196 and positions().targettarget.y == 195.5)

-- Buttons: painted once; debuffs show their type; the sweep is made and shown;
-- the time text is off and stacks on by default.
local buff, debuff = spawn(box, "buffs"), spawn(box, "debuffs")
assert(buff.width == 18 and not buff.cancel and not buff.dispel and buff.registered.icon == buff.auro.icon)
assert(#debuff.dispel == 4 and near(debuff.dispel[1][2].customDispelColorMap.None[1], 0.8))
assert(buff.auro.sweep and buff.registered.sweep == buff.auro.sweep and not buff.auro.sweep.hidden)
assert(buff.auro.timeLayer.hidden and not buff.auro.countLayer.hidden)
set("units.player.auraTime", true)
set("units.player.auraStacks", false)
set("units.player.auraSweep", false)
assert(not buff.auro.timeLayer.hidden and buff.auro.countLayer.hidden and buff.auro.sweep.hidden)
assert(spawn(box, "buffs").auro.sweep.hidden, "new buttons follow")
set("units.player.auraSweep", true)
assert(not buff.auro.sweep.hidden)

-- A bigger icon: 7 a row, still one row; the pet above stays.
set("units.player.auraSize", 30)
assert(buff.width == 30 and box.layouts.buffs.elementWidth == 30 and player.auraRow.height == 31)
assert(positions().pet.y == 196)

-- A new filter set builds its own container; the old one is kept for later.
local made = #state.containers
set("units.player.buffCount", 6)
local six = player.auro.auraContainer
assert(six ~= box and box.hidden and not six.hidden and six.groups.buffs.opts.maxFrameCount == 6)
assert(#state.containers == made + 1)
set("units.player.buffCount", 3)
assert(player.auro.auraContainer == box and not box.hidden and six.hidden and #state.containers == made + 1)
set("units.target.onlyMyDebuffs", false)
assert(target.auro.auraContainer.groups.debuffs.filter == "HARMFUL")
set("units.target.onlyMyBuffs", true)
assert(target.auro.auraContainer.groups.buffs.filter == "HELPFUL|PLAYER")

-- Only short buffs: the client leaves out buffs over a minute; a client
-- without candidate filters shows them all.
assert(target.auro.auraContainer.groups.buffs.opts.candidateFilters == nil)
set("units.target.shortBuffs", true)
local short = target.auro.auraContainer.groups.buffs.opts.candidateFilters
assert(short and short.maxDuration == 60 and target.auro.auraContainer.groups.debuffs.opts.candidateFilters == nil)
set("units.target.shortBuffs", false)
state.refuseFilters = true
set("units.target.buffCount", 7) -- a new set, so a new container
set("units.target.shortBuffs", true)
assert(target.auro.auraContainer.groups.buffs and target.auro.auraContainer.groups.buffs.opts.candidateFilters == nil)
state.refuseFilters = nil
set("units.target.shortBuffs", false)
set("units.target.buffCount", 8)

-- The refresh highlight: your own icons only, an accent edge the client shows.
set("units.target.onlyMyDebuffs", true)
local mine = spawn(target.auro.auraContainer, "debuffs")
assert(target.auro.auraContainer.groups.debuffs.filter == "HARMFUL|PLAYER")
assert(mine.pandemic and #mine.pandemic == 4 and mine.auro.refresh and not mine.auro.refresh.hidden)
assert(mine.pandemic[1].hidden, "the client shows the edges in the window")
set("units.target.auraRefresh", false)
assert(mine.auro.refresh.hidden)
set("units.target.auraRefresh", true)
set("units.target.onlyMyDebuffs", false)
local anyone = spawn(target.auro.auraContainer, "debuffs")
assert(anyone.pandemic == nil and not anyone.auro.refresh, "no highlight on others' debuffs")

-- No icons: no row; the target of target above stays.
set("units.target.buffCount", 0)
set("units.target.debuffCount", 0)
assert(target.auraRow.hidden and not target.auro.auraContainer and positions().targettarget.y == 195.5)
set("units.target.buffCount", 8)
assert(not target.auraRow.hidden and target.auraRow.height == 19 and positions().targettarget.y == 195.5)

-- Bigger focus rows leave the frames around it where they are.
set("units.focus.auraSize", 30)
assert(positions().focus.y == 250 and positions().focustarget.y == 257)
set("units.focus.auraSize", 18)
set("units.player.auraSize", 18)

-- The debuff type border: one client button whose four edges line the frame,
-- in the debuff's type color, on friendly units only.
local border = player.dispelBorder.containers.HARMFUL
assert(border and not border.hidden and border.auroUnit == "player" and border.groups.dispel.opts.maxFrameCount == 1)
local edge = spawn(border, "dispel")
assert(#edge.dispel == 4 and edge.dispel[1][2].showWithoutDispelType == false and edge.auro.edges[1].points[1][2] == player)
local colors = edge.dispel[1][2].customDispelColorMap
assert(near(colors.Magic[3], 1) and colors.None[4] == 0, "untyped debuffs draw no border")
env.UnitCanAssist = function(_, unit) return unit ~= "target" end
UnitFrame:Update(target)
UnitFrame:Update(player)
assert(target.dispelBorder.containers.HARMFUL.hidden and not border.hidden, "an enemy's debuffs are yours")
set("units.player.dispelOnlyMine", true)
local mine = player.dispelBorder.containers["HARMFUL|RAID"]
assert(mine and not mine.hidden and border.hidden)
set("units.player.dispelHighlight", false)
assert(mine.hidden and border.hidden)
set("units.player.dispelHighlight", true)
set("units.player.dispelOnlyMine", false)

-- A vehicle: the rows follow the frame's unit.
player.unit = "vehicle"
UnitFrame:Update(player)
assert(box.auroUnit == "vehicle" and border.auroUnit == "vehicle")
player.unit = "player"
UnitFrame:Update(player)

-- Damaged counts go back to their defaults.
units().focus.debuffCount, units().focus.auraSize, units().pet.auraSweep = 99, 2, "yes"
local repaired = frames:Repair(profile())
table.sort(repaired)
assert(table.concat(repaired, ",") == "focus.auraSize,focus.debuffCount,pet.auraSweep", table.concat(repaired, ","))
assert(units().focus.debuffCount == 12 and units().focus.auraSize == 18)

-- In combat a change waits.
state.combat = true
set("units.focus.auraSize", 24)
assert(focus.auraRow.height == 57)
afterCombat()
assert(focus.auraRow.height == 100 and positions().focustarget.y == 257)
set("units.focus.auraSize", 18)
assert(#state.errors == 0, tostring(state.errors[1]))

-- A client without the container's enums keeps Blizzard's buff frame.
env, state, engine = newClient({ containers = false })
assert(engine:SetModuleEnabled("AuroFrames", true))
assert(not env.AuroFramesBuffs and env.BuffFrame:GetParent() == env.UIParent)
assert(not engine.Layout:GetEntry("AuroFrames:buffs").spec.isActive(), "no mover for a box that cannot show")
assert(not env.AuroFramesPlayer.auraRow and env.AuroEngineDB.namespaces.AuroFrames.profiles.Default.positions.focus.y == 250,
    "no rows, no room")

-- A client that refuses the aura groups keeps it too, and says so once.
env, state, engine = newClient({ refuse = true })
assert(engine:SetModuleEnabled("AuroFrames", true))
assert(env.AuroFramesBuffs.hidden and env.BuffFrame:GetParent() == env.UIParent)
local logged = 0
for _, item in ipairs(engine.Log.entries) do
    if item.event == "auras.groups" then logged = logged + item.count end
end
assert(logged == 1)
assert(engine:SetOption("AuroFrames", "playerAuras.sort", "name"))
assert(env.BuffFrame:GetParent() == env.UIParent and boxes(state) == 1, "no retry until a reload")

print("AuroEngine and AuroFrames: client aura buttons, player buff and debuff boxes, cancel, debuff borders, "
    .. "weapon enchants, sorting, growth, frame aura rows, filters, dispel borders, "
    .. "frame types, fallbacks, layout, repair and combat passed")

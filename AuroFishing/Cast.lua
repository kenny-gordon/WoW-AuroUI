-- AuroFishing's casting (FSH-01 to FSH-04): a click on the world casts
-- Fishing, or puts a lure on the pole first; loot is taken while a pole is
-- equipped. Docs/Reviews/M17-AuroFishing.md.
--
-- How a click casts: the chosen mouse button is watched with
-- GLOBAL_MOUSE_DOWN/UP. When the click qualifies, AuroFishing's own binding
-- owner gets an override binding that makes the press click AuroFishing's
-- hidden cast button; the binding goes again on release. Only out of combat:
-- as combat starts, the owner's state driver clears the binding and the
-- button's own snippet clears its action, both in secure code. Nothing is
-- written on Blizzard's frames.
local addonName, fishing = ...
local engine = AuroEngine
local Data = fishing.Data
local IsSecret, SafeNumber = engine.IsSecret, engine.SafeNumber

fishing.BUTTONS = {
    { value = "LeftButton", label = "Left mouse", binding = "BUTTON1" },
    { value = "RightButton", label = "Right mouse", binding = "BUTTON2" },
    { value = "MiddleButton", label = "Middle mouse", binding = "BUTTON3" },
    { value = "Button4", label = "Mouse button 4", binding = "BUTTON4" },
    { value = "Button5", label = "Mouse button 5", binding = "BUTTON5" },
}
fishing.CLICKS = { { value = "double", label = "Double click" }, { value = "single", label = "Single click" } }
fishing.LURE_CHOICES = {
    { value = "smart", label = "Smart (none at full skill)" },
    { value = "weakest", label = "Weakest first" },
    { value = "strongest", label = "Strongest first" },
}
local BUTTON = {}
for _, entry in ipairs(fishing.BUTTONS) do BUTTON[entry.value] = entry end
local MIN_DOUBLE = 0.05

local state = { lastClick = 0, clearOnUp = false, lootOpen = false, paused = false, armed = false }
fishing.state = state
local owner, button, pending

-- What the player has ------------------------------------------------------------------------

local function itemInfo(item)
    local get = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
    if type(get) ~= "function" then return nil end
    local ok, _, _, _, _, _, classID, subclassID = pcall(get, item)
    if not ok then return nil end
    return SafeNumber(classID), SafeNumber(subclassID)
end

function fishing:PoleEquipped()
    local id = GetInventoryItemID("player", Data.MAIN_HAND)
    if IsSecret(id) or type(id) ~= "number" then return false end
    local classID, subclassID = itemInfo(id)
    return classID == Data.POLE_CLASS and Data.POLE_SUBCLASSES[subclassID] == true
end

function fishing:SpellName()
    if C_Spell and C_Spell.GetSpellName then
        for _, id in ipairs(Data.SPELLS) do
            local name = engine.SafeString(C_Spell.GetSpellName(id))
            if name then return name end
        end
    end
    return "Fishing"
end

-- Fishing skill and its maximum, or nil.
function fishing:Skill()
    if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local ok, _, _, _, index = pcall(GetProfessions)
        index = ok and SafeNumber(index) or nil
        if index then
            local got, _, _, rank, maximum = pcall(GetProfessionInfo, index)
            rank, maximum = got and SafeNumber(rank) or nil, got and SafeNumber(maximum) or nil
            if rank then return rank, maximum end
        end
    end
    return nil
end

local function count(item)
    local get = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
    if type(get) ~= "function" then return 0 end
    local ok, value = pcall(get, item)
    return ok and SafeNumber(value, 0) or 0
end

-- The lures in the bags the skill allows, weakest first.
function fishing:Lures()
    local skill, list = self:Skill() or 0, {}
    for _, lure in ipairs(Data.LURES) do
        local have = count(lure.id)
        if have > 0 and skill >= lure.skill then list[#list + 1] = { id = lure.id, count = have, bonus = lure.bonus } end
    end
    table.sort(list, function(a, b)
        if a.bonus == b.bonus then return a.id < b.id end
        return a.bonus < b.bonus
    end)
    return list
end

local function poleEnchanted()
    if type(GetWeaponEnchantInfo) ~= "function" then return true end
    local ok, has = pcall(GetWeaponEnchantInfo)
    if not ok or IsSecret(has) then return true end
    return has and true or false
end

-- The lure the next cast puts on the pole, or nil.
function fishing:LureFor()
    local db = self.db
    if not (db and db.lures) or not self:PoleEquipped() or poleEnchanted() then return nil end
    if db.lureChoice == "smart" then
        local skill, maximum = self:Skill()
        if skill and maximum and skill >= maximum then return nil end
    end
    local list = self:Lures()
    local lure = db.lureChoice == "strongest" and list[#list] or list[1]
    return lure and lure.id
end

-- Why a cast cannot start now, or nil.
function fishing:Blocker()
    if state.paused then return "Fishing is paused. Use /auro fishing resume." end
    if InCombatLockdown() then return "Casting waits for combat to end." end
    if state.lootOpen then return "Casting waits while the loot window is open." end
    if not self:PoleEquipped() then return "Equip a fishing pole to cast." end
    local channel = UnitChannelInfo("player")
    local cast = type(UnitCastingInfo) == "function" and UnitCastingInfo("player") or nil
    if IsSecret(channel) or IsSecret(cast) or channel or cast then return "A spell is already being cast." end
    if SafeNumber(GetUnitSpeed("player"), 1) > 0 then return "Stand still to cast." end
    return nil
end

-- Why the cursor's place stops a cast, or nil.
function fishing:CursorBlocker()
    local unit = UnitExists("mouseover")
    if IsSecret(unit) or unit then return "Move the cursor off units to cast." end
    local focus = engine.GetMouseFocus()
    if focus ~= nil and focus ~= rawget(_G, "WorldFrame") then return "Move the cursor over the world to cast." end
    return nil
end

-- The binding --------------------------------------------------------------------------------

local function cancelPending()
    if pending then pending:Cancel(); pending = nil end
end

local function clearBinding()
    cancelPending()
    if owner and not InCombatLockdown() and type(ClearOverrideBindings) == "function" then
        ClearOverrideBindings(owner)
    end
    state.armed, state.lastClick, state.clearOnUp = false, 0, false
end
fishing.ClearBinding = clearBinding

local function arm(onDown)
    if InCombatLockdown() or type(SetOverrideBindingClick) ~= "function" then return end
    local lure = fishing:LureFor()
    button:SetAttribute("type", lure and "item" or "spell")
    button:SetAttribute("item", lure and ("item:" .. lure) or nil)
    button:SetAttribute("target-slot", lure and Data.MAIN_HAND or nil)
    button:SetAttribute("spell", not lure and fishing:SpellName() or nil)
    button:SetAttribute("useOnKeyDown", onDown and true or false)
    SetOverrideBindingClick(owner, true, BUTTON[fishing.db.button].binding, button:GetName(), "LeftButton")
    state.armed = true
end

local function blocked()
    return fishing:Blocker() or fishing:CursorBlocker()
end

function fishing:OnMouse(event, which)
    local db = self.db
    if event == "GLOBAL_MOUSE_UP" then
        if state.clearOnUp then
            state.clearOnUp = false
            cancelPending()
            pending = self.handle:After(0, clearBinding)
            return
        end
        if which ~= db.button or state.lastClick <= 0 then return end
        if GetTime() - state.lastClick > db.window or blocked() then
            clearBinding()
            return
        end
        -- The first click of a double click: the second press casts.
        arm(true)
        return
    end
    if which ~= db.button or blocked() then
        if state.lastClick > 0 or state.armed then clearBinding() end
        return
    end
    local now = GetTime()
    if db.click == "single" then
        cancelPending()
        state.lastClick = 0
        arm(false)
        state.clearOnUp = true
        return
    end
    local delta = now - state.lastClick
    if state.lastClick > 0 and delta >= MIN_DOUBLE and delta <= db.window then
        state.lastClick = 0
        cancelPending()
        state.clearOnUp = true
    else
        state.lastClick = now
        cancelPending()
        pending = self.handle:After(db.window, function()
            pending = nil
            clearBinding()
        end)
    end
end

-- Loot ---------------------------------------------------------------------------------------

function fishing:OnLoot(event)
    state.lootOpen = event ~= "LOOT_CLOSED"
    clearBinding()
    if event ~= "LOOT_OPENED" or not (self.db.autoLoot and self:PoleEquipped()) then return end
    local ok = pcall(function()
        for slot = SafeNumber(GetNumLootItems(), 0), 1, -1 do LootSlot(slot) end
        CloseLoot()
    end)
    if ok then
        self.lootWarned = false
    elseif not self.lootWarned then
        self.lootWarned = true
        self.handle:Say("Looting failed; loot by hand.")
    end
end

-- Pausing and status -------------------------------------------------------------------------

function fishing:SetPaused(paused)
    state.paused = paused and true or false
    clearBinding()
end

function fishing:Status()
    local blocker = self:Blocker()
    if blocker then return blocker end
    local entry = BUTTON[self.db.button]
    local ready = "Ready: " .. (self.db.click == "single" and "click " or "double-click ") .. entry.label:lower()
        .. " on the water."
    local lure = self:LureFor()
    return ready .. (lure and (" The next click puts a lure on the pole (item " .. lure .. ").")
        or " The next click casts.")
end

-- Frames -------------------------------------------------------------------------------------

function fishing:Build()
    if owner then return end
    owner = CreateFrame("Frame", "AuroFishingBindings", UIParent, "SecureHandlerStateTemplate")
    owner:SetAttribute("_onstate-combat", [[ if newstate == "combat" then self:ClearBindings() end ]])
    RegisterStateDriver(owner, "combat", "[combat] combat; safe")
    button = CreateFrame("Button", "AuroFishingCastButton", UIParent,
        "SecureActionButtonTemplate,SecureHandlerStateTemplate")
    button:SetSize(1, 1)
    button:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
    button:SetAlpha(0)
    button:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    button:SetAttribute("_onstate-combat", [[ if newstate == "combat" then self:SetAttribute("type", nil) end ]])
    RegisterStateDriver(button, "combat", "[combat] combat; safe")
    button:SetScript("PreClick", function(self)
        if InCombatLockdown() then return end
        if blocked() then
            self:SetAttribute("type", nil)
            clearBinding()
        end
    end)
    button:SetScript("PostClick", function(_, _, down)
        local single = fishing.db.click == "single"
        if (single and not down) or (not single and down) then clearBinding() end
    end)
    self.owner, self.button = owner, button
end

-- Turned off: no binding and no action.
function fishing:Stop()
    clearBinding()
    state.lootOpen = false
    if button and not InCombatLockdown() then button:SetAttribute("type", nil) end
end

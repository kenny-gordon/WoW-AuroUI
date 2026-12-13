-- AuroClick's attributes: what each click does on a unit button, written as
-- Blizzard's secure attributes, so Blizzard's code decides at click time, in
-- combat too. Ported from EverClick (ClickCast.lua, Hover.lua).
--   - Every attribute is saved before AuroClick writes it and put back when
--     AuroClick turns off, the frame leaves or is excluded (after combat).
--   - Friendly and Hostile use Blizzard's helpbutton / harmbutton remap.
--   - In combat and Out of combat swap values through a secure state driver.
--   - Nothing is written as a field on another addon's or Blizzard's frame:
--     AuroClick's state is in its own weak tables.
local addonName, click = ...
local engine = AuroEngine

local SECURE_PREFIX = click.SECURE_PREFIX
-- Types Blizzard's unit button treats as its own interactions.
local UNIT_INTERACTIONS = { target = true, menu = true, togglemenu = true }

local states = setmetatable({}, { __mode = "k" }) -- frame -> { attributes, controller, written }
click.states = states

local function usable(frame)
    local kind = type(frame)
    if (kind ~= "table" and kind ~= "userdata") or type(frame.SetAttribute) ~= "function"
        or type(frame.GetAttribute) ~= "function" then
        return false
    end
    return not (frame.IsForbidden and frame:IsForbidden())
end
click.Usable = usable

-- A frame AuroClick may bind: a protected secure button that takes clicks.
function click:Eligible(frame)
    if not usable(frame) or type(frame.RegisterForClicks) ~= "function" then return false end
    if frame.IsObjectType and not frame:IsObjectType("Button") then return false end
    if frame.IsProtected and not frame:IsProtected() then return false end
    return true
end

-- Writes one attribute; with state.collect it only records it (the combat
-- driver and the header collect values to replay them).
local function write(frame, state, attribute, value)
    state.written = state.written or {}
    state.written[attribute] = value
    if state.collect then
        state.collect[attribute] = { value = value }
        return
    end
    if not state.attributes[attribute] then
        state.attributes[attribute] = { value = frame:GetAttribute(attribute) }
    end
    frame:SetAttribute(attribute, value)
end

local function restore(frame, state)
    if usable(frame) then
        for attribute, saved in pairs(state.attributes) do frame:SetAttribute(attribute, saved.value) end
    end
    state.attributes, state.written = {}, nil
end

local function applyOne(frame, state, combo, action, set)
    if not click:IsValidAction(action) then return end
    local prefix, num = click:ParseCombo(combo)
    if not prefix then return end
    prefix = SECURE_PREFIX[prefix] or prefix
    if set == "friendly" or set == "hostile" then
        local suffix = "ac" .. set .. tostring(num):gsub("%-", "")
        -- With Blizzard Click Casting, SecureUnitButton_OnClick reads the type
        -- before the remap and drops Target or menu clicks with no native
        -- binding. The unremapped click gets an empty type so it passes, and
        -- the other reaction falls back to what All units had (EverClick).
        local typeKey = prefix .. "type" .. num
        local fallback = state.written and state.written[typeKey]
        if C_ClickBindings and type(num) == "number" and (fallback == nil or UNIT_INTERACTIONS[fallback]) then
            write(frame, state, typeKey, "")
            if fallback then
                local other = set == "friendly" and "harmbutton" or "helpbutton"
                write(frame, state, prefix .. other .. num, "acfallback" .. num)
                write(frame, state, prefix .. "type-acfallback" .. num, fallback)
            end
        end
        write(frame, state, prefix .. (set == "friendly" and "helpbutton" or "harmbutton") .. num, suffix)
        num = "-" .. suffix
    else
        write(frame, state, prefix .. "helpbutton" .. num, false)
        write(frame, state, prefix .. "harmbutton" .. num, false)
    end
    write(frame, state, prefix .. "type" .. num, action.type == "none" and "" or action.type)
    if action.type == "spell" then
        write(frame, state, prefix .. "spell" .. num, action.spell)
    elseif action.type == "item" then
        write(frame, state, prefix .. "item" .. num, action.item)
    elseif action.type == "macro" then
        if action.macro then
            write(frame, state, prefix .. "macro" .. num, action.macro)
        else
            -- A saved macro wins over macro text in Blizzard's secure button.
            write(frame, state, prefix .. "macro" .. num, "")
            write(frame, state, prefix .. "macrotext" .. num, action.macrotext)
        end
    end
end

-- The sets for one combat state, in priority order (later wins); keys (hover
-- true) or mouse clicks (false).
function click:ApplyEntries(frame, state, hover, mode)
    local sets = { "general" }
    if mode then sets[#sets + 1] = mode end
    sets[#sets + 1], sets[#sets + 2] = "friendly", "hostile"
    for _, set in ipairs(sets) do
        for _, entry in ipairs(self:Entries(set)) do
            if self:IsKeyCombo(entry.combo) == hover then applyOne(frame, state, entry.combo, entry.action, set) end
        end
    end
end

local CONDITION = [[
    if self:GetAttribute("ac-condition-enabled") then
        local target = self:GetFrameRef("target")
        for i = 1, self:GetAttribute("ac-count") do
            target:SetAttribute(self:GetAttribute("ac-attribute" .. i), self:GetAttribute(newstate .. i))
        end
        if self:GetAttribute("ac-refresh") then self:RunAttribute("ac-refresh") end
    end
]]
click.CONDITION = CONDITION

function click:ConditionsSupported()
    return type(RegisterStateDriver) == "function" and type(UnregisterStateDriver) == "function"
        and type(SecureHandlerSetFrameRef) == "function"
end

function click:RestoreConditions(state)
    local controller = state.controller
    if not controller then return end
    controller:SetAttribute("ac-condition-enabled", false)
    UnregisterStateDriver(controller, "auroclick")
    controller:SetAttribute("state-auroclick", nil)
end

local function hasEntries(set)
    for _ in pairs(click:Set(set)) do return true end
    return false
end

-- Writes the frame's bindings. With In combat or Out of combat bindings, a
-- state driver swaps the values that differ; the out-of-combat values are
-- written now. owner: the secure handler that holds the two sets (made once).
function click:ApplyConfigured(frame, state, hover)
    state.written = nil
    if not (hasEntries("combat") or hasEntries("ooc")) then return self:ApplyEntries(frame, state, hover) end
    if not self:ConditionsSupported() then
        if not self.warnedConditions then
            self.warnedConditions = true
            engine.Log:Warn(addonName, "conditions", "In combat and Out of combat sets need secure state drivers.")
        end
        return self:ApplyEntries(frame, state, hover)
    end
    local maps, attributes = {}, {}
    for _, mode in ipairs({ "combat", "ooc" }) do
        local capture = { collect = {} }
        self:ApplyEntries(nil, capture, hover, mode)
        maps[mode] = capture.collect
        for attribute in pairs(capture.collect) do attributes[attribute] = true end
    end
    local controller = state.controller or state.owner or CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    state.controller = controller
    SecureHandlerSetFrameRef(controller, "target", frame)
    local names = {}
    for attribute in pairs(attributes) do names[#names + 1] = attribute end
    table.sort(names)
    for i, attribute in ipairs(names) do
        if not state.attributes[attribute] then
            state.attributes[attribute] = { value = frame:GetAttribute(attribute) }
        end
        controller:SetAttribute("ac-attribute" .. i, attribute)
        for _, mode in ipairs({ "combat", "ooc" }) do
            local value = maps[mode][attribute] or state.attributes[attribute]
            controller:SetAttribute(mode .. i, value.value)
            if mode == "ooc" then frame:SetAttribute(attribute, value.value) end
        end
    end
    controller:SetAttribute("ac-count", #names)
    controller:SetAttribute("_onstate-auroclick", CONDITION)
    controller:SetAttribute("ac-condition-enabled", true)
    RegisterStateDriver(controller, "auroclick", "[combat] combat; ooc")
end

-- Everything AuroClick wrote, back to what it was. Out of combat.
function click:RestoreFrame(frame)
    local state = states[frame]
    if state then
        self:RestoreConditions(state)
        restore(frame, state)
    end
    if self.RestoreHover then self:RestoreHover(frame) end
end

-- One pass over every bound frame: restore, then write the current bindings
-- where AuroClick should act. Out of combat (Core runs it through WhenSafe).
function click:Sync()
    if InCombatLockdown() then return self:Apply() end
    if self.Header then self.Header:UndoAll() end
    for frame in pairs(states) do self:RestoreFrame(frame) end
    for frame in pairs(states) do
        if not self.frames[frame] then states[frame] = nil end
    end
    local running = self:IsRunning()
    if running then
        for frame in pairs(self.frames) do
            if usable(frame) and not self:IsExcluded(frame) then
                local state = states[frame] or { attributes = {} }
                states[frame] = state
                self:ApplyConfigured(frame, state, false)
                if self.ApplyHover then self:ApplyHover(frame) end
            end
        end
    end
    if self.Header then self.Header:Refresh(running) end
    if self.ApplyGlobal then self:ApplyGlobal(running) end
end

-- True when AuroClick acts now: on, set up, and not paused for Blizzard's
-- bindings. click.active, not the handle: the handle still reads as on while
-- the module turns off.
function click:IsRunning()
    return self.db ~= nil and self.active == true and not self.nativeConflict
end

-- Every change goes through here: one pass after combat, the latest wins.
function click:Apply()
    engine:WhenSafe(addonName .. ":sync", function() click:Sync() end)
end
